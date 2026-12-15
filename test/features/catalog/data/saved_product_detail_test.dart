import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/network/public_catalog_cache.dart';
import 'package:mobishop_store_app/core/network/store_api_client.dart';
import 'package:mobishop_store_app/core/network/store_api_exception.dart';
import 'package:mobishop_store_app/features/catalog/data/datasources/catalog_remote_data_source.dart';
import 'package:mobishop_store_app/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:mobishop_store_app/features/catalog/data/repositories/cms_preview_catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/product/application/product_detail_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _id = 644930;
const _list = '/wp-json/wc/store/v1/products';
const _detail = '$_list/$_id';
const _bridge = '/wp-json/mobishop/v1/products/$_id/variations';

class _Woo implements StoreApiClient {
  bool published = false;
  bool offline = false;
  bool hidden = false;
  final reads = <String>[];

  @override
  Future<StoreApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    reads.add(path);
    if (offline) {
      throw const StoreApiException(
        kind: StoreApiFailureKind.connection,
        message: 'offline',
      );
    }
    if (hidden) {
      if (path == _list) return const StoreApiResponse(data: []);
      throw const StoreApiException(
        kind: StoreApiFailureKind.notFound,
        statusCode: 404,
        message: 'Product no longer visible',
      );
    }
    final variations = [
      for (final size in ['6-12m', if (published) '18-24'])
        {
          'id': size == '6-12m' ? 644931 : 644933,
          'attributes': [
            {'name': 'المقاس', 'value': size},
          ],
          'is_in_stock': true,
          'is_purchasable': true,
          'max_purchase_quantity': 2,
        },
    ];
    if (path == _bridge) return StoreApiResponse(data: variations);
    final product = {
      'id': _id,
      'type': 'variable',
      'sku': 'ITEM07',
      'attributes': [
        {
          'id': 4,
          'name': 'المقاس',
          'taxonomy': 'pa_المقاس',
          'has_variations': true,
          'terms': [
            {'id': 620, 'name': '18-24', 'slug': '18-24'},
            {'id': 749, 'name': '6-12m', 'slug': '6-12m'},
          ],
        },
      ],
      'variations': variations,
      'name': published ? 'Updated product' : 'Original product',
    };
    return StoreApiResponse(data: path == _list ? [product] : product);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final route in {
    'Home': CatalogProductQuery(homeCardsOnly: true),
    'catalog': CatalogProductQuery(),
    'wishlist': CatalogProductQuery(includeIds: [_id]),
    'shared product': null,
  }.entries) {
    test(
      'ITEM07 after restart from ${route.key} uses fresh name and stock',
      () async {
        final woo = _Woo();
        const store = 'https://store.example';
        final old = StoreApiCatalogRemoteDataSource(
          PublicCatalogCache(woo, store: store),
        );
        final query = route.value;
        if (query != null) await old.fetchProducts(query);
        await old.fetchProduct(_id);
        await old.fetchVariations(_id);
        await Future<void>.delayed(Duration.zero);
        woo.published = true;
        woo.reads.clear();

        final changes = StreamController<int>.broadcast(sync: true);
        addTearDown(changes.close);
        final cache = PublicCatalogCache(woo, store: store);
        changes.stream.listen((_) => cache.invalidate());
        final repo = CatalogRepositoryImpl(
          StoreApiCatalogRemoteDataSource(cache),
          changes: changes.stream,
        );
        addTearDown(repo.dispose);
        if (query != null) {
          final page = await repo.getProducts(query);
          expect(page.fromSnapshot, isTrue);
          expect(page.items.single.name, 'Original product');
        }
        final screen = ProductDetailController(
          repository: repo,
          productId: _id,
        );
        addTearDown(screen.dispose);
        await Future.wait([screen.load(), repo.getProduct(_id)]);
        await Future<void>.delayed(Duration.zero);
        expect(screen.product?.name, 'Updated product');
        final key = screen.optionGroups.single.key;
        expect(screen.isOptionAvailable(key, '18-24'), isTrue);
        screen.selectOption(key, '18-24');
        expect(screen.selectedVariationAvailableQuantity, 2);
        expect(woo.reads, [if (query != null) _list, _detail, _bridge]);

        // Reverting the name while viewing it must not restore it from disk.
        woo.published = false;
        changes.add(1);
        await Future<void>.delayed(Duration.zero);
        expect(screen.product?.name, 'Original product');
        expect(screen.isOptionAvailable(key, '18-24'), isFalse);
        expect(woo.reads, [
          if (query != null) _list,
          _detail,
          _bridge,
          _detail,
          _bridge,
        ]);
      },
    );
  }

  test('a hidden product cannot reopen from a saved Home listing', () async {
    final woo = _Woo()..published = true;
    const store = 'https://store.example';
    final query = CatalogProductQuery(homeCardsOnly: true);
    final first = StoreApiCatalogRemoteDataSource(
      PublicCatalogCache(woo, store: store),
    );
    await first.fetchProducts(query);
    await first.fetchProduct(_id);
    await Future<void>.delayed(Duration.zero);
    woo.hidden = true;
    final repo = CatalogRepositoryImpl(
      StoreApiCatalogRemoteDataSource(PublicCatalogCache(woo, store: store)),
    );
    addTearDown(repo.dispose);
    expect((await repo.getProducts(query)).fromSnapshot, isTrue);
    final screen = ProductDetailController(repository: repo, productId: _id);
    addTearDown(screen.dispose);
    await screen.load();
    expect(screen.status, ProductDetailStatus.empty);
    expect(screen.product, isNull);
    expect(screen.canAddToCart, isFalse);
    expect((await repo.getProducts(query)).items, isEmpty);
  });

  test(
    'live preview clears a product missing from a refreshed catalog',
    () async {
      var revision = 0;
      final changes = StreamController<int>.broadcast();
      addTearDown(changes.close);
      final repo = CmsPreviewCatalogRepository(
        live: true,
        changes: changes.stream,
        revision: () => revision,
        catalog: () async => {},
        fetchPage: (_) async => {
          'products': [
            if (revision == 0)
              {
                'store_api_product': {'id': _id, 'name': 'ITEM07'},
              },
          ],
        },
      );
      final screen = ProductDetailController(repository: repo, productId: _id);
      addTearDown(screen.dispose);
      await screen.load();
      expect(screen.product?.id, _id);
      changes.add(++revision);
      await Future<void>.delayed(Duration.zero);
      expect(screen.product, isNull);
      expect(screen.status, ProductDetailStatus.empty);
    },
  );

  for (final adding in [false, true]) {
    test(
      'hide and re-enable while viewing a product (cart busy: $adding)',
      () async {
        final woo = _Woo()..published = true;
        final changes = StreamController<int>.broadcast(sync: true);
        addTearDown(changes.close);
        final cache = PublicCatalogCache(woo, store: 'https://store.example');
        changes.stream.listen((_) => cache.invalidate());
        final repo = CatalogRepositoryImpl(
          StoreApiCatalogRemoteDataSource(cache),
          changes: changes.stream,
        );
        addTearDown(repo.dispose);
        final screen = ProductDetailController(
          repository: repo,
          productId: _id,
        );
        addTearDown(screen.dispose);
        final search = CatalogProductQuery(search: 'ITEM07');
        expect((await repo.getProducts(search)).items.single.sku, 'ITEM07');
        await screen.load();
        await Future<void>.delayed(Duration.zero);
        screen.selectOption(screen.optionGroups.single.key, '18-24');
        expect(screen.canAddToCart, isTrue);
        final pending = Completer<void>();
        final cart = adding ? screen.addToCart((_) => pending.future) : null;
        woo.hidden = true;
        changes.add(1);
        await Future<void>.delayed(Duration.zero);
        if (cart != null) {
          pending.complete();
          await cart;
          await Future<void>.delayed(Duration.zero);
        }
        expect(screen.status, ProductDetailStatus.empty);
        expect(screen.product, isNull);
        expect(screen.selectedAttributes, isEmpty);
        expect(screen.variations, isEmpty);
        expect(screen.canAddToCart, isFalse);
        expect((await repo.getProducts(search)).items, isEmpty);
        woo.hidden = false;
        changes.add(2);
        await Future<void>.delayed(Duration.zero);
        expect(screen.status, ProductDetailStatus.success);
        expect(screen.product?.name, 'Updated product');
        expect((await repo.getProducts(search)).items.single.sku, 'ITEM07');
      },
    );
  }

  test(
    'offline detail falls back to disk then retries and joins concurrent reads',
    () async {
      final woo = _Woo()..published = true;
      const store = 'https://store.example';
      final old = PublicCatalogCache(woo, store: store);
      await old.get(_detail);
      await old.get(_bridge);
      await Future<void>.delayed(Duration.zero);
      final cache = PublicCatalogCache(woo, store: store);
      final source = StoreApiCatalogRemoteDataSource(cache);
      woo.offline = true;
      expect((await source.fetchProduct(_id)).name, 'Updated product');
      expect(await source.fetchVariations(_id), hasLength(2));
      woo.offline = false;
      woo.published = false;
      woo.reads.clear();
      final results = await Future.wait([
        source.fetchProduct(_id),
        source.fetchProduct(_id),
      ]);
      expect(results.every((p) => p.name == 'Original product'), isTrue);
      expect(await source.fetchVariations(_id), hasLength(1));
      expect(woo.reads, [_detail, _bridge]);
    },
  );
}
