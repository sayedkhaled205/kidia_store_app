import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Installation authority is separate from customer authentication. No account
/// credential is persisted here, including while a detach waits for connectivity.
class PushBindingStore {
  PushBindingStore(String storeUrl, {FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(
              resetOnError: false,
              storageNamespace: 'mobishop_push_bindings_v2',
            ),
            iOptions: IOSOptions(
              accountName: 'mobishop_push_bindings_v2',
              synchronizable: false,
            ),
          ),
      _key =
          'mobishop_push_binding_v2_${sha256.convert(utf8.encode(storeUrl.trim().replaceFirst(RegExp(r'/$'), '')))}';

  final FlutterSecureStorage _storage;
  final String _key;
  static final Map<String, Future<void>> _pending = {};

  Future<T> _exclusive<T>(Future<T> Function() action) {
    final result = (_pending[_key] ?? Future<void>.value()).then(
      (_) => action(),
    );
    final settled = result.then<void>((_) {}, onError: (Object _) {});
    _pending[_key] = settled;
    settled.whenComplete(() {
      if (identical(_pending[_key], settled)) _pending.remove(_key);
    });
    return result;
  }

  Future<Map<String, dynamic>> _read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) {
      final random = Random.secure();
      String secret(int bytes) => List.generate(
        bytes,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      return {
        'id': secret(16),
        'proof': secret(32),
        'revision': 0,
        'detach': false,
      };
    }
    final value = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(value['id'] as String? ?? '') ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(value['proof'] as String? ?? '') ||
        value['revision'] is! int ||
        (value['revision'] as int) < 0 ||
        value['detach'] is! bool) {
      // Do not silently replace lost authority and orphan an existing binding.
      throw const FormatException('Invalid stored push binding');
    }
    return value;
  }

  Future<Map<String, dynamic>> next({required bool detach}) =>
      _exclusive(() async {
        final value = await _read();
        value['revision'] = (value['revision'] as int) + 1;
        if (detach) value['detach'] = true;
        await _write(value);
        return value;
      });

  Future<Map<String, dynamic>?> pendingDetach() => _exclusive(() async {
    final value = await _read();
    return value['detach'] == true ? value : null;
  });

  Future<void> acknowledge(int revision) => _exclusive(() async {
    final value = await _read();
    if (value['revision'] != revision) return;
    value['detach'] = false;
    await _write(value);
  });

  Future<void> _write(Map<String, dynamic> value) async {
    final encoded = jsonEncode(value);
    await _storage.write(key: _key, value: encoded);
    if (await _storage.read(key: _key) != encoded) {
      throw StateError('Push binding persistence could not be verified');
    }
  }

  static Map<String, dynamic> request(Map<String, dynamic> state) => {
    'binding_version': 2,
    'installation_id': state['id'],
    'installation_proof': state['proof'],
    'revision': state['revision'],
  };
}
