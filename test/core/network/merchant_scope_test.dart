import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobishop_store_app/core/network/public_catalog_cache.dart';
import 'package:mobishop_store_app/core/network/store_api_client.dart';

class MerchantReader implements StoreApiClient {
  MerchantReader(this.label);
  String label;
  int calls = 0;
  final gate = Completer<void>();

  @override
  Future<StoreApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    calls++;
    await gate.future;
    return StoreApiResponse(
      data: [
        {'id': 7, 'name': label, 'page': queryParameters?['page']},
      ],
      statusCode: 200,
    );
  }
}

const first = 'https://merchant-alpha.invalid';
const second = 'https://merchant-beta.invalid';
const path = '/wp-json/wc/store/v1/products';

Future<String> read(
  PublicCatalogCache c, {
  int page = 1,
  bool reverse = false,
}) async {
  final res = await c.get(
    path,
    queryParameters: reverse
        ? {'per_page': 12, 'page': page}
        : {'page': page, 'per_page': 12},
  );
  final item = (res.data as List).single as Map;
  expect(item['id'], 7);
  expect(item['page'], page);
  return item['name'] as String;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
    'two merchants merge 100 duplicate requests each and invalidate independently',
    () async {
      final ra = MerchantReader('A'), rb = MerchantReader('B');
      final a = PublicCatalogCache(ra, store: first),
          b = PublicCatalogCache(rb, store: second);
      final batchA = Future.wait(
        List.generate(100, (i) => read(a, reverse: i.isOdd)),
      );
      final batchB = Future.wait(
        List.generate(100, (i) => read(b, reverse: i.isOdd)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));
      ra.gate.complete();
      rb.gate.complete();
      expect(await batchA, everyElement('A'));
      expect(await batchB, everyElement('B'));
      expect([ra.calls, rb.calls], [1, 1]);
      expect(await read(a), 'A');
      expect(await read(b), 'B');
      expect([ra.calls, rb.calls], [1, 1]);
      ra.label = 'A-v2';
      a.invalidate();
      expect(await read(a), 'A-v2');
      expect(await read(b), 'B');
      expect([ra.calls, rb.calls], [2, 1]);
      expect(await read(b, page: 2), 'B');
      expect([ra.calls, rb.calls], [2, 2]);
    },
  );
  test(
    'restored caches stay separate with identical product IDs while the network is pending',
    () async {
      final ra = MerchantReader('A')..gate.complete();
      final rb = MerchantReader('B')..gate.complete();
      expect(await read(PublicCatalogCache(ra, store: first)), 'A');
      expect(await read(PublicCatalogCache(rb, store: second)), 'B');
      final prefs = await SharedPreferences.getInstance();
      final keys = [
        first,
        second,
      ].map((s) => 'public_catalog_v1:${Uri.encodeComponent(s)}');
      for (int i = 0; i < 200 && !keys.every(prefs.containsKey); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(prefs.getKeys(), containsAll(keys));
      final nextA = MerchantReader('A-new'), nextB = MerchantReader('B-new');
      try {
        final restored = await Future.wait([
          read(PublicCatalogCache(nextB, store: second)),
          read(PublicCatalogCache(nextA, store: first)),
        ]).timeout(const Duration(seconds: 3));
        expect(restored, ['B', 'A']);
      } finally {
        nextA.gate.complete();
        nextB.gate.complete();
      }
    },
  );
}
