import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../analytics/installation_client_id.dart';
import '../config/app_config.dart';

/// Optional, pseudonymous attribution. Never sends an account, token or order data.
abstract final class PushCheckoutAttribution {
  static String _key(Uri endpoint) => 'mobishop_push_click_${endpoint.origin}';

  static String _owner(String? token) => (token?.trim() ?? '').isEmpty
      ? 'guest'
      : sha256.convert(utf8.encode(token!.trim())).toString();

  static Future<void> opened(
    Uri endpoint, {
    String? sessionToken,
    bool Function()? isCurrent,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final client = await InstallationClientId.load(
      AppConfig.apiBaseUrl,
      requireExisting: true,
    );
    if (client.isEmpty || isCurrent?.call() == false) return;
    // One record prevents a timestamp and client from different clicks being
    // combined. The bearer itself is never stored with attribution.
    await preferences.setString(
      '${_key(endpoint)}_v2',
      jsonEncode({
        'client': client,
        'owner': _owner(sessionToken),
        'clicked': DateTime.now().millisecondsSinceEpoch,
      }),
    );
  }

  static Future<Map<String, String>> headers(
    Uri checkout, {
    String? sessionToken,
  }) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString('${_key(checkout)}_v2');
      final Map<String, dynamic>? record = raw == null
          ? null
          : Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final owner = _owner(sessionToken);
      if (record == null ? owner != 'guest' : record['owner'] != owner) {
        return const {};
      }
      final clicked = record == null
          ? preferences.getInt(_key(checkout))
          : record['clicked'];
      final client = await InstallationClientId.load(
        AppConfig.apiBaseUrl,
        requireExisting: true,
      );
      final clickedClient = record == null
          ? (preferences.getString('${_key(checkout)}_client') ??
                preferences.getString('mobishop_push_client_id'))
          : record['client'];
      if (clicked is! int ||
          clickedClient != client ||
          !RegExp(r'^[a-zA-Z0-9_-]{8,160}$').hasMatch(client)) {
        return const {};
      }
      final age = DateTime.now().millisecondsSinceEpoch - clicked;
      if (age < 0 || age > const Duration(days: 7).inMilliseconds) {
        return const {};
      }
      return {'X-MobiShop-Push-Client': client};
    } catch (_) {
      // Optional evidence must never prevent an order submission.
      return const {};
    }
  }
}
