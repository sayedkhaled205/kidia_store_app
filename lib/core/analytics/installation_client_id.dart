import 'dart:math';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// One pseudonymous cart/push identifier per merchant, never an authorization proof.
abstract final class InstallationClientId {
  static Future<void>? _pending;

  static Future<String> load(
    String storeUrl, {
    Future<SharedPreferences>? preferences,
    bool requireExisting = false,
  }) {
    final result = (_pending ?? Future<void>.value()).then((_) async {
      final uri = Uri.parse(storeUrl.trim());
      final scope = uri
          .replace(
            scheme: uri.scheme.toLowerCase(),
            host: uri.host.toLowerCase(),
            query: null,
            fragment: null,
          )
          .toString()
          .replaceFirst(RegExp(r'/$'), '');
      final key =
          'mobishop_installation_client_v2_${sha256.convert(utf8.encode(scope))}';
      final prefs = await (preferences ?? SharedPreferences.getInstance());
      bool valid(String? id) =>
          id != null && RegExp(r'^[a-zA-Z0-9_-]{8,64}$').hasMatch(id);
      final current = prefs.getString(key);
      if (valid(current)) return current!;
      String? chosen;
      final migration = prefs.getString('mobishop_client_migrated_store_v2');
      if (migration == null || migration == scope) {
        final analytics = prefs.getString(
          'mobishop_mobile_analytics_client_v1',
        );
        final push = prefs.getString('mobishop_push_client_id');
        chosen = valid(analytics)
            ? analytics
            : valid(push)
            ? push
            : null;
      }
      if (chosen == null && requireExisting) return '';
      chosen ??= List.generate(
        24,
        (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      if (migration == null &&
          !await prefs.setString('mobishop_client_migrated_store_v2', scope)) {
        throw StateError('Installation migration could not be stored');
      }
      if (!await prefs.setString(key, chosen)) {
        throw StateError('Installation identity could not be stored');
      }
      return chosen;
    });
    final settled = result.then<void>((_) {}, onError: (Object _) {});
    _pending = settled;
    settled.whenComplete(() {
      if (identical(_pending, settled)) _pending = null;
    });
    return result;
  }
}
