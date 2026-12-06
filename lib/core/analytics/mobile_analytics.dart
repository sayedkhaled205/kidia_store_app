import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/cart/domain/entities/cart.dart';
import '../config/app_config.dart';
import '../commerce/commerce_connection.dart';

final mobileAnalyticsProvider = Provider<MobileAnalytics>((Ref ref) {
  return MobileAnalytics();
});

/// Sends first-party, decision-focused commerce events to the store itself.
///
/// Tracking never blocks a customer action. CMS previews, fixture builds and
/// unconfigured development builds deliberately do not emit events.
class MobileAnalytics {
  MobileAnalytics({Dio? dio, Future<SharedPreferences>? preferences})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 4),
              receiveTimeout: const Duration(seconds: 4),
              sendTimeout: const Duration(seconds: 4),
              followRedirects: false,
            ),
          ),
      // The public constructor parameter remains `preferences` for test injection.
      // ignore: prefer_initializing_formals
      _preferences = preferences;

  static const String _clientKey = 'mobishop_mobile_analytics_client_v1';
  static const String _legacyQueueKey = 'mobishop_mobile_analytics_queue_v1';
  static final String _sessionId = _randomIdentifier();

  String get _queueKey =>
      'mobishop_mobile_analytics_queue_v2:'
      '${sha256.convert(utf8.encode(_storeUri.toString()))}';

  final Dio _dio;
  Future<SharedPreferences>? _preferences;
  bool _flushing = false;
  Future<void> _pipeline = Future<void>.value();

  Future<void> track(
    String event, {
    int objectId = 0,
    String label = '',
    num value = 0,
    String currency = '',
    int orderId = 0,
    Map<String, Object?> properties = const <String, Object?>{},
    String authToken = '',
  }) async {
    if (!_enabled) return;
    try {
      final token = _credential(authToken);
      final owner = _owner(token);
      final String stableEventId = orderId > 0 && event == 'purchase'
          ? 'mobile-purchase-$orderId'
          : orderId > 0 && event == 'purchase_item' && objectId > 0
          ? 'mobile-purchase-item-$orderId-$objectId'
          : 'mobile-event-${_randomIdentifier()}';
      final Future<void> operation = _pipeline.then((_) async {
        await _enqueue(<String, Object?>{
          'event_id': stableEventId,
          'event': event,
          'client_id': await _clientId(),
          'session_id': _sessionId,
          if (objectId > 0) 'object_id': objectId,
          if (label.trim().isNotEmpty) 'label': label.trim(),
          if (value > 0) 'value': value,
          if (currency.trim().isNotEmpty)
            'currency': currency.trim().toUpperCase(),
          if (orderId > 0) 'order_id': orderId,
          if (properties.isNotEmpty) 'properties': properties,
        }, owner: owner);
        await _flush(authToken: token);
      });
      _pipeline = operation.catchError((Object _) {});
      await operation;
    } on Object {
      // Analytics must never interrupt shopping, authentication or checkout.
    }
  }

  Future<void> captureCart(Cart cart, {String authToken = ''}) async {
    if (!_enabled) return;
    try {
      await _post('/wp-json/mobishop/v1/analytics/cart', <String, Object?>{
        'client_id': await _clientId(),
        'session_id': _sessionId,
        'items': cart.items
            .map(
              (item) => <String, Object?>{
                'product_id': item.productId,
                'name': item.name,
                'quantity': item.quantity,
              },
            )
            .toList(growable: false),
        'total_minor': int.tryParse(cart.totals.priceMinor) ?? 0,
        'currency': cart.totals.currency.code,
        'currency_minor_unit': cart.totals.currency.minorUnit,
      }, authToken: _credential(authToken));
    } catch (_) {
      // Cart recovery data is best-effort and never blocks cart updates.
    }
  }

  void trackInBackground(
    String event, {
    int objectId = 0,
    String label = '',
    num value = 0,
    String currency = '',
    int orderId = 0,
    Map<String, Object?> properties = const <String, Object?>{},
    String authToken = '',
  }) {
    unawaited(
      track(
        event,
        objectId: objectId,
        label: label,
        value: value,
        currency: currency,
        orderId: orderId,
        properties: properties,
        authToken: authToken,
      ),
    );
  }

  void captureCartInBackground(Cart cart, {String authToken = ''}) {
    unawaited(captureCart(cart, authToken: authToken));
  }

  bool get _enabled {
    if (AppConfig.isCmsPreview ||
        AppConfig.useMockHomeLayout ||
        !AppConfig.hasConfiguredStore) {
      return false;
    }
    try {
      return AppConfig.commercePlatform == CommercePlatform.wooCommerce;
    } on AppConfigurationException {
      // Configuration errors belong to startup, not best-effort tracking.
      return false;
    }
  }

  Uri get _storeUri {
    final store = Uri.parse(AppConfig.apiBaseUrl.trim());
    if (store.scheme != 'https' ||
        store.host.isEmpty ||
        store.userInfo.isNotEmpty ||
        store.hasQuery ||
        store.hasFragment) {
      throw const FormatException(
        'Analytics requires the HTTPS merchant origin.',
      );
    }
    return store.replace(path: store.path.replaceFirst(RegExp(r'/+$'), ''));
  }

  Future<void> _post(
    String path,
    Map<String, Object?> payload, {
    required String authToken,
  }) async {
    final store = _storeUri;
    final target = store.replace(path: '${store.path}$path');
    final response = await _dio.postUri<void>(
      target,
      data: payload,
      options: Options(
        followRedirects: false,
        maxRedirects: 0,
        headers: authToken.isEmpty
            ? null
            : <String, String>{'X-MobiShop-Session': authToken},
      ),
    );
    if (response.realUri.userInfo.isNotEmpty ||
        response.realUri.origin != store.origin ||
        response.statusCode == null ||
        response.statusCode! < 200 ||
        response.statusCode! >= 300) {
      throw const FormatException('Analytics response could not be verified.');
    }
  }

  static String _credential(String value) {
    final token = value.trim();
    if (token.length > 512 ||
        token.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f)) {
      throw const FormatException('Invalid analytics session.');
    }
    return token;
  }

  static String _owner(String token) =>
      token.isEmpty ? 'guest' : sha256.convert(utf8.encode(token)).toString();

  Future<List<String>> _readQueue(SharedPreferences preferences) async {
    // v1 has no owner evidence. Never assign its backlog to today's account.
    // Discard only optional analytics records, not the stable client ID/cart.
    if (preferences.containsKey(_legacyQueueKey)) {
      await preferences.remove(_legacyQueueKey);
    }
    return List<String>.from(
      preferences.getStringList(_queueKey) ?? const <String>[],
    );
  }

  Future<String> _clientId() async {
    final SharedPreferences preferences = await (_preferences ??=
        SharedPreferences.getInstance());
    final String existing = preferences.getString(_clientKey)?.trim() ?? '';
    if (existing.length >= 8 && existing.length <= 64) {
      return existing;
    }
    final String created = _randomIdentifier();
    await preferences.setString(_clientKey, created);
    return created;
  }

  Future<void> _enqueue(
    Map<String, Object?> payload, {
    required String owner,
  }) async {
    final SharedPreferences preferences = await (_preferences ??=
        SharedPreferences.getInstance());
    final List<String> queue = await _readQueue(preferences);
    // Only a one-way session fingerprint is stored, never its credential.
    queue.add(jsonEncode({'owner': owner, 'payload': payload}));
    if (queue.length > 200) {
      queue.removeRange(0, queue.length - 200);
    }
    await preferences.setStringList(_queueKey, queue);
  }

  Future<void> _flush({String authToken = ''}) async {
    if (_flushing) return;
    _flushing = true;
    try {
      final SharedPreferences preferences = await (_preferences ??=
          SharedPreferences.getInstance());
      final owner = _owner(authToken);
      final List<String> queue = await _readQueue(preferences);
      var index = 0;
      while (index < queue.length) {
        Map<String, Object?> payload;
        String recordOwner;
        try {
          final record = jsonDecode(queue[index]) as Map;
          recordOwner = record['owner'] as String;
          if (recordOwner != 'guest' &&
              !RegExp(r'^[a-f0-9]{64}$').hasMatch(recordOwner)) {
            throw const FormatException('Invalid analytics owner.');
          }
          if (recordOwner != 'guest' && recordOwner != owner) {
            // Some public activity deliberately has no session. It cannot
            // authorize replay, nor prove that the customer has changed.
            if (owner == 'guest') {
              index++;
              continue;
            }
            // A different/expired session cannot lend this record its identity.
            throw const FormatException('Obsolete analytics owner.');
          }
          payload = Map<String, Object?>.from(record['payload'] as Map);
        } on Object {
          queue.removeAt(index);
          await preferences.setStringList(_queueKey, queue);
          continue;
        }
        try {
          await _post(
            '/wp-json/mobishop/v1/analytics/event',
            payload,
            // Guest activity stays anonymous even if a login flushes it later.
            authToken: recordOwner == 'guest' ? '' : authToken,
          );
        } on Object {
          // Keep this event and every later event for the next app activity.
          break;
        }
        queue.removeAt(index);
        await preferences.setStringList(_queueKey, queue);
      }
    } finally {
      _flushing = false;
    }
  }

  static String _randomIdentifier() {
    final Random random = Random.secure();
    final StringBuffer value = StringBuffer();
    for (int index = 0; index < 24; index += 1) {
      value.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return value.toString();
  }
}
