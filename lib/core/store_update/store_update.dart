import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'storefront_codes.dart';

/// A null check means "unknown". A successful check without a URL means
/// the store has no compatible upgrade (including a withdrawn release).
class StoreCheck {
  const StoreCheck.current() : url = null;
  const StoreCheck.available(Uri this.url);

  final Uri? url;
}

class StoreUpdate {
  static const _channel = MethodChannel('app.woomobile/store_update');

  static Future<String?> installedBuild() =>
      _channel.invokeMethod<String>('installedBuild');

  static Future<StoreCheck?> check() async {
    final fields = await _channel.invokeMapMethod<String, dynamic>('check');
    if (fields == null) return null;
    if (defaultTargetPlatform == TargetPlatform.android) {
      return googlePlay(fields);
    }
    if (defaultTargetPlatform != TargetPlatform.iOS) return null;

    final country = storefrontCodes[fields['region']];
    final bundle = fields['bundleId'];
    if (country == null || bundle is! String || bundle.isEmpty) return null;
    // No commerce credentials, cookies or customer data go to the catalog.
    final client = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 3),
        receiveTimeout: const Duration(seconds: 4),
        followRedirects: false,
        responseType: ResponseType.plain,
      ),
    );
    try {
      final reply = await client.get<String>(
        'https://itunes.apple.com/lookup',
        queryParameters: {
          'bundleId': bundle,
          'country': country,
          'entity': 'software',
        },
      );
      if (reply.statusCode != 200 || reply.data == null) return null;
      final body = jsonDecode(reply.data!);
      if (body is! Map<String, dynamic>) return null;
      return appStore(fields, body);
    } finally {
      client.close(force: true);
    }
  }

  static StoreCheck? googlePlay(Map<String, dynamic> fields) {
    if (fields['available'] == false) return const StoreCheck.current();
    final id = fields['package'];
    final installed = fields['installed'];
    final offered = fields['offered'];
    if (fields['available'] != true ||
        id is! String ||
        !RegExp(
          r'^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z][a-zA-Z0-9_]*)+$',
        ).hasMatch(id) ||
        installed is! int ||
        installed <= 0 ||
        offered is! int ||
        offered <= 0) {
      return null;
    }
    if (offered <= installed) return const StoreCheck.current();
    return StoreCheck.available(
      Uri.https('play.google.com', '/store/apps/details', {'id': id}),
    );
  }

  static StoreCheck? appStore(
    Map<String, dynamic> fields,
    Map<String, dynamic> body,
  ) {
    final country = storefrontCodes[fields['region']];
    final results = body['results'];
    if (country == null || results is! List) return null;
    if (results.isEmpty && body['resultCount'] == 0) {
      return const StoreCheck.current();
    }
    if (results.length != 1 || body['resultCount'] != 1) {
      return null;
    }
    final entry = results.single;
    if (entry is! Map ||
        entry['wrapperType'] != 'software' ||
        entry['bundleId'] is! String ||
        entry['bundleId'] != fields['bundleId']) {
      return null;
    }
    final id = entry['trackId'];
    final released = DateTime.tryParse(
      entry['currentVersionReleaseDate']?.toString() ?? '',
    );
    final newer = _compare(entry['version'], fields['version']);
    final compatible = _compare(fields['os'], entry['minimumOsVersion']);
    if (id is! int ||
        id <= 0 ||
        released == null ||
        !released.isUtc ||
        newer == null ||
        compatible == null) {
      return null;
    }
    if (newer <= 0 || compatible < 0 || released.isAfter(DateTime.now())) {
      return const StoreCheck.current();
    }
    return StoreCheck.available(
      Uri.https('apps.apple.com', '/$country/app/id$id'),
    );
  }

  // Marketing versions, not CFBundleVersion or the design revision.
  static int? _compare(Object? left, Object? right) {
    final pattern = RegExp(r'^[0-9]{1,9}(\.[0-9]{1,9}){0,2}$');
    if (left is! String ||
        right is! String ||
        !pattern.hasMatch(left) ||
        !pattern.hasMatch(right)) {
      return null;
    }
    final a = left.split('.');
    final b = right.split('.');
    for (var i = 0; i < 3; i++) {
      final diff = (i < a.length ? int.parse(a[i]) : 0).compareTo(
        i < b.length ? int.parse(b[i]) : 0,
      );
      if (diff != 0) return diff;
    }
    return 0;
  }

  static Future<bool> open(Uri url) async {
    if (url.host == 'play.google.com') {
      final market = Uri(
        scheme: 'market',
        host: 'details',
        queryParameters: url.queryParameters,
      );
      try {
        if (await launchUrl(market, mode: LaunchMode.externalApplication)) {
          return true;
        }
      } on PlatformException {
        // Try the HTTPS listing if the native scheme isn't available.
      }
    }
    return launchUrl(url, mode: LaunchMode.externalApplication);
  }
}

/// Remember a positive result across restarts only for the same installation.
/// A different binary or an explicit withdrawal invalidates the old lock.
class ConfirmedUpdate {
  static const _key = 'mobishop.confirmed_store_update.v1';
  String? _build;

  Future<Uri?> restore() async {
    final build = await StoreUpdate.installedBuild();
    if (build == null || build.isEmpty) return null;
    _build = build;
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_key);
    if (saved == null || saved.length != 2 || saved.first != build) return null;
    final url = Uri.tryParse(saved.last);
    if (url == null ||
        url.scheme != 'https' ||
        url.userInfo.isNotEmpty ||
        url.hasPort) {
      return null;
    }
    if (build.startsWith('android:') &&
        url.host == 'play.google.com' &&
        url.path == '/store/apps/details' &&
        url.queryParameters['id'] == build.split(':')[1]) {
      return url;
    }
    if (build.startsWith('ios:') &&
        url.host == 'apps.apple.com' &&
        RegExp(r'^/[a-z]{2}/app/id[0-9]+$').hasMatch(url.path)) {
      return url;
    }
    return null;
  }

  Future<void> save(Uri? url) async {
    final build = _build;
    if (build == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (url == null) {
      await prefs.remove(_key);
    } else {
      await prefs.setStringList(_key, [build, url.toString()]);
    }
  }
}
