import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/network/catalog_snapshot.dart';
import 'package:mobishop_store_app/core/network/public_catalog_cache.dart';
import 'package:mobishop_store_app/core/network/store_api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Product {
  _Product(this.id);
  final int id;
  int visits = 0;

  Map<String, dynamic> toJson() {
    visits++;
    return {'id': id, 'name': 'حذاء "أبيض" 👟'};
  }
}

class _Catalog implements StoreApiClient {
  final products = <_Product>[];
  String? payload;

  @override
  Future<StoreApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    final product = _Product(products.length + 1);
    products.add(product);
    return StoreApiResponse(data: payload ?? [product], statusCode: 200);
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const path = '/wp-json/wc/store/v1/products';
  const store = 'catalog-parts';
  final key = PublicCatalogCache.snapshotPreferenceKey(store);
  tearDown(SharedPreferences.resetStatic);

  test(
    'separate writes never re-encode older pages or duplicate escaped keys',
    () async {
      const channel = MethodChannel('plugins.flutter.io/shared_preferences');
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'getAll') return <String, Object>{};
        if (call.method == 'setString') return true;
        throw StateError(call.method);
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final network = _Catalog();
      final cache = PublicCatalogCache(network, store: store);
      const query = {'search': 'أبيض "M" \\ 👟'};
      for (var page = 1; page <= 16; page++) {
        await cache.get(path, queryParameters: {...query, 'page': page});
        await Future<void>.delayed(Duration.zero);
      }
      final raw = (await SharedPreferences.getInstance()).getString(key)!;
      final pages = jsonDecode(raw) as Map;
      expect(pages.length, 16);
      expect(
        network.products.map((product) => product.visits),
        everyElement(1),
      );
      // The first page has left the hot decoded set. It remains available
      // without a second request or a change to its cache key.
      final first = await cache.get(
        path,
        queryParameters: {'page': 1, ...query},
      );
      expect(first.data, [
        {'id': 1, 'name': 'حذاء "أبيض" 👟'},
      ]);
      expect(network.products, hasLength(16));
    },
  );

  test(
    'an 8 Mi-character snapshot drops just the oldest members on overflow',
    () async {
      const channel = MethodChannel('plugins.flutter.io/shared_preferences');
      const limit = PublicCatalogCache.maxBytes;
      final saved = DateTime.utc(2026, 12, 14);
      final entry = {
        'saved': saved.millisecondsSinceEpoch,
        'headers': {},
        'data': 'ع' * 100000,
      };
      final initial = jsonEncode({
        for (var index = 0; index < 83; index++) 'page"$index': entry,
      });
      expect(initial.length, lessThanOrEqualTo(limit));
      final persisted = Completer<String>();
      SharedPreferences.resetStatic();
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'getAll') return {'flutter.$key': initial};
        if (call.method == 'setString') {
          persisted.complete(call.arguments['value'] as String);
          return true;
        }
        throw StateError(call.method);
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final network = _Catalog()..payload = 'x' * 500000;
      final cache = PublicCatalogCache(network, store: store, now: () => saved);
      await cache.get(path);
      final stored = await persisted.future.timeout(const Duration(seconds: 6));
      final raw = await decodeCatalogSnapshot(stored, limit);
      final values = jsonDecode(raw) as Map;
      expect(values.keys.first, 'page"5');
      expect(values.keys.last, '$path?{}');
      expect(values.values.last['data'], network.payload);
      expect(raw.length, lessThanOrEqualTo(limit));
      expect(raw.length + jsonEncode(entry).length, greaterThan(limit));
      final restored = await readCatalogEntries(stored, limit);
      expect(restored.keys, values.keys);
      expect(jsonDecode(restored.values.first), entry);
    },
  );
}
