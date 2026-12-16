import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/network/public_catalog_cache.dart';
import 'package:mobishop_store_app/core/network/store_api_client.dart';
import 'package:mobishop_store_app/core/network/store_api_exception.dart';
import 'package:mobishop_store_app/features/catalog/data/datasources/catalog_remote_data_source.dart';
import 'package:mobishop_store_app/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _bridge = '/wp-json/mobishop/v1/products/42/variations';
const _store = 'https://shop.example';

StoreApiResponse _response(int quantity) => StoreApiResponse(
  statusCode: 200,
  data: [
    {
      'id': 43,
      'attributes': [
        {'name': 'Color', 'taxonomy': 'pa_color', 'value': 'blue'},
      ],
      'max_purchase_quantity': quantity,
      'is_in_stock': quantity > 0,
      'image': {
        'src': 'https://shop.example/blue.jpg',
        'thumbnail': 'https://shop.example/blue-small.jpg',
      },
    },
  ],
);

class _Woo implements StoreApiClient {
  final calls = <String>[];
  final started = Completer<void>();
  Future<StoreApiResponse> Function() respond = () async => _response(2);

  @override
  Future<StoreApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) {
    calls.add(path);
    if (!started.isCompleted) started.complete();
    if (path != _bridge) throw StateError('Unexpected fallback: $path');
    return respond();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  CatalogRepositoryImpl repository(
    PublicCatalogCache cache, {
    Stream<int>? changes,
  }) {
    final repo = CatalogRepositoryImpl(
      StoreApiCatalogRemoteDataSource(cache),
      changes: changes,
    );
    addTearDown(repo.dispose);
    return repo;
  }

  for (final overlap in [true, false]) {
    test(
      'preview shares one public bridge read with tap, overlapping: $overlap',
      () async {
        final woo = _Woo();
        final response = Completer<StoreApiResponse>();
        woo.respond = () => response.future;
        final repo = repository(PublicCatalogCache(woo, store: _store));
        final preview = repo.previewVariations(42);
        await woo.started.future;
        if (!overlap) {
          response.complete(_response(2));
          await preview;
        }
        final purchase = repo.getVariations(42);
        if (overlap) {
          await Future<void>.delayed(Duration.zero);
          response.complete(_response(2));
        }
        final hint = (await preview).single;
        expect(hint.image?.thumbnail?.path, '/blue-small.jpg');
        expect((await purchase).single.maxPurchaseQuantity, 2);
        expect(woo.calls, [_bridge]);
      },
    );
  }

  test(
    'an offline preview cannot promote yesterday’s stock into a later tap',
    () async {
      final woo = _Woo();
      final old = PublicCatalogCache(woo, store: _store);
      await old.get(_bridge);
      await Future<void>.delayed(Duration.zero);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.containsKey(PublicCatalogCache.snapshotPreferenceKey(_store)),
        isTrue,
      );
      final repo = repository(PublicCatalogCache(woo, store: _store));
      woo.respond = () async => throw const StoreApiException(
        kind: StoreApiFailureKind.connection,
        message: 'offline',
      );
      expect(await repo.previewVariations(42), isEmpty);
      woo.respond = () async => _response(0);
      expect((await repo.getVariations(42)).single.isInStock, isFalse);
      expect(woo.calls, [_bridge, _bridge, _bridge]);
    },
  );

  test(
    'missing bridge never speculates via the variation batch fallback',
    () async {
      final woo = _Woo()
        ..respond = () async => throw const StoreApiException(
          kind: StoreApiFailureKind.notFound,
          statusCode: 404,
          message: 'no bridge',
        );
      final repo = repository(PublicCatalogCache(woo, store: _store));
      expect(await repo.previewVariations(42), isEmpty);
      expect(woo.calls, [_bridge]);
      woo.respond = () async => _response(6);
      expect((await repo.getVariations(42)).single.maxPurchaseQuantity, 6);
      expect(woo.calls, [_bridge, _bridge]);
    },
  );

  test(
    'an invalidated in-flight preview cannot supply stock or images',
    () async {
      final woo = _Woo();
      final changes = StreamController<int>.broadcast(sync: true);
      addTearDown(changes.close);
      final cache = PublicCatalogCache(woo, store: _store);
      changes.stream.listen((_) => cache.invalidate());
      final repo = repository(cache, changes: changes.stream);
      final reply = Completer<StoreApiResponse>();
      woo.respond = () => reply.future;
      final preview = repo.previewVariations(42);
      await woo.started.future;
      await Future<void>.delayed(Duration.zero);
      changes.add(1);
      woo.respond = () async => _response(7);
      final purchase = repo.getVariations(42);
      reply.complete(_response(2));
      expect(await preview, isEmpty);
      expect((await purchase).single.maxPurchaseQuantity, 7);
      expect(woo.calls, [_bridge, _bridge]);
    },
  );

  test(
    'a completed preview does not populate the repository stock cache',
    () async {
      final woo = _Woo();
      final cache = PublicCatalogCache(woo, store: _store);
      final repo = repository(cache);
      expect(await repo.previewVariations(42), hasLength(1));
      cache.invalidate();
      woo.respond = () async => _response(8);
      expect((await repo.getVariations(42)).single.maxPurchaseQuantity, 8);
      expect(woo.calls, [_bridge, _bridge]);
    },
  );
}
