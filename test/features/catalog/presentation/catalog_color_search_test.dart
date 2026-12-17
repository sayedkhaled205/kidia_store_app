import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file/file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/core/analytics/mobile_analytics.dart';
import 'package:mobishop_store_app/features/catalog/presentation/catalog_cover_prefetch.dart';
import 'package:mobishop_store_app/features/brands/domain/entities/store_brand.dart';
import 'package:mobishop_store_app/features/brands/presentation/providers/brands_providers.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_attribute.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_variation.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';
import 'package:mobishop_store_app/features/catalog/presentation/pages/catalog_product_list_screen.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_filter_sheet.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_grid.dart';
import 'package:mobishop_store_app/shared/widgets/product/shared_product_card_provider.dart';

import '../../wishlist/support/wishlist_test_data.dart';

const _product = CatalogProduct(
  id: 42,
  name: 'Jacket',
  slug: 'jacket',
  sku: 'JK42',
  type: 'variable',
  isInStock: true,
  brands: [CatalogCategory(id: 10, name: 'Cloud', slug: 'cloud')],
  prices: wishlistMoney,
  attributes: [
    CatalogProductAttribute(
      id: 1,
      name: 'Color',
      taxonomy: 'pa_color',
      hasVariations: true,
      terms: [
        CatalogAttributeTerm(id: 1, name: 'Brown', slug: 'brown'),
        CatalogAttributeTerm(id: 2, name: 'Burgundy', slug: 'burgundy'),
        CatalogAttributeTerm(id: 3, name: 'Red', slug: 'red'),
      ],
    ),
  ],
);

const _search = CatalogProductListRequest(search: ' jk42 ', searchOnly: true);

CatalogVariation _row(int id, String color, {String? thumb}) =>
    CatalogVariation(
      id: id,
      attributes: [
        CatalogVariationAttribute(
          name: 'Color',
          taxonomy: 'pa_color',
          value: color,
        ),
      ],
      image: CatalogImage(
        source: Uri.parse('https://img.invalid/$color.jpg'),
        thumbnail: Uri.parse(thumb ?? 'https://img.invalid/$color-small.jpg'),
      ),
    );

final _rows = [
  _row(1, 'red'),
  _row(2, 'brown'),
  _row(3, 'brown'),
  _row(4, 'burgundy'),
];

class _Repository extends FakeWishlistCatalogRepository
    implements CatalogVariationPreviewSource {
  _Repository({CatalogPage<CatalogProduct>? page})
    : super(onGetProducts: (_) async => page ?? catalogPage([_product]));
  final variations = Completer<List<CatalogVariation>>();
  final requested = <int>[];
  @override
  Future<List<CatalogVariation>> previewVariations(int productId) {
    requested.add(productId);
    return variations.future;
  }
}

class _Images implements BaseCacheManager {
  final urls = <String>[];
  @override
  Future<File> getSingleFile(
    String url, {
    String? key,
    Map<String, String>? headers,
  }) async {
    urls.add(url);
    throw StateError('Offline');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Analytics implements MobileAnalytics {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #trackInBackground) return null;
    return super.noSuchMethod(invocation);
  }
}

void main() {
  // Keep the lazy default cache from opening platform storage in widget tests.
  setUpAll(() {
    CachedNetworkImageProvider.defaultCacheManager = _Images();
  });

  CatalogProductListController controller(
    _Repository repo, [
    CatalogProductListRequest request = _search,
  ]) {
    final list = CatalogProductListController(repo, request: request);
    addTearDown(list.dispose);
    return list;
  }

  test('confirmed search warms one card, never snapshots or lists', () async {
    const snapshot = CatalogPage<CatalogProduct>(
      items: [_product],
      page: 1,
      perPage: 20,
      totalItems: 1,
      totalPages: 1,
      fromSnapshot: true,
    );
    final warmed = <CatalogProduct>[];
    for (final page in [
      snapshot,
      catalogPage([_product, wishlistProductOne]),
      catalogPage([_product]),
    ]) {
      final list = CatalogProductListController(
        _Repository(page: page),
        request: _search,
        onSearchMatch: warmed.add,
      );
      addTearDown(list.dispose);
      await list.loadInitial();
    }
    expect(warmed, [_product]);
  });

  test('compact uploads include PNG and stay inside the store', () {
    final store = Uri.parse('https://shop.example');
    final source = store.resolve('/wp-content/uploads/original.jpg');
    Uri? candidate(String path) => compactCoverForCache(
      CatalogImage(source: source, compactVariant: store.resolve(path)),
      store,
    );
    for (final ext in ['jpg', 'PNG', 'webp', 'jpeg']) {
      final path = '/wp-content/uploads/item-768x768.$ext';
      expect(candidate(path), store.resolve(path));
    }
    for (final path in [
      '//other.example/wp-content/uploads/item.png',
      'http://shop.example/wp-content/uploads/item.png',
      '/wp-content/uploads/item.png?token=a',
      '/wp-content/uploads/item.png#x',
      '/wp-content/uploads/item.svg',
      '/wp-content/uploads/original.jpg',
      '/private/item.png',
    ]) {
      expect(candidate(path), isNull, reason: path);
    }
  });

  test(
    'only a fresh exact match without colors prepares related items',
    () async {
      const plain = CatalogProduct(
        id: 58,
        name: 'Trousers',
        slug: 'trousers',
        sku: 'JK42',
        type: 'simple',
        prices: wishlistMoney,
        categories: [CatalogCategory(id: 7, name: 'Kids', slug: 'kids')],
      );
      final match = controller(_Repository(page: catalogPage([plain])));
      await match.loadInitial();
      expect(match.takeRelatedSearchMatch(), same(plain));
      expect(match.takeRelatedSearchMatch(), isNull);
      final color = controller(_Repository());
      await color.loadInitial();
      expect(color.takeRelatedSearchMatch(), isNull);
      final partial = controller(
        _Repository(page: catalogPage([plain])),
        const CatalogProductListRequest(search: 'jk', searchOnly: true),
      );
      await partial.loadInitial();
      expect(partial.takeRelatedSearchMatch(), isNull);
    },
  );

  for (final exact in [true, false]) {
    testWidgets(
      'brands load on opening filters for an exact SKU only, exact: $exact',
      (tester) async {
        final products = Completer<CatalogPage<CatalogProduct>>();
        final brands = Completer<List<StoreBrand>>();
        var brandReads = 0;
        final repo = _Repository()..variations.complete(const []);
        repo.onGetProducts = (_) => products.future;
        final request = exact
            ? _search
            : const CatalogProductListRequest(search: 'jk', searchOnly: true);
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) =>
                  Scaffold(body: CatalogProductListView(request: request)),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mobileAnalyticsProvider.overrideWithValue(_Analytics()),
              catalogRepositoryProvider.overrideWithValue(repo),
              catalogFilterBrandsProvider.overrideWith((_) {
                brandReads++;
                return brands.future;
              }),
              sharedProductCardProvider.overrideWithValue(null),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pump();
        expect(repo.productQueries.single.search, exact ? 'jk42' : 'jk');
        expect(brandReads, 0);
        products.complete(catalogPage([_product]));
        await tester.pumpAndSettle();
        final grid = tester.widget<CatalogProductGrid>(
          find.byType(CatalogProductGrid),
        );
        expect(grid.items.single.id, _product.id);
        expect(brandReads, exact ? 0 : 1);
        await tester.tap(find.byKey(const Key('catalog-filter-button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(CatalogProductFilterSheet), findsOneWidget);
        expect(brandReads, 1);
        brands.complete([
          const StoreBrand(id: 10, name: 'Cloud', slug: 'cloud'),
        ]);
        await tester.pumpAndSettle();
        final sheet = tester.widget<CatalogProductFilterSheet>(
          find.byType(CatalogProductFilterSheet),
        );
        expect(sheet.brands.single.name, 'Cloud');
        expect(find.byKey(const Key('catalog-brand-filter')), findsOneWidget);
        expect(brandReads, 1);
        expect(repo.productQueries, hasLength(1));
      },
    );
  }

  for (final editing in [false, true]) {
    testWidgets(
      'search paints first and prepares only the confirmed color tiles, typing: $editing',
      (tester) async {
        final repo = _Repository();
        final previous = CachedNetworkImageProvider.defaultCacheManager;
        final cache = _Images();
        CachedNetworkImageProvider.defaultCacheManager = cache;
        addTearDown(
          () => CachedNetworkImageProvider.defaultCacheManager = previous,
        );
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const Scaffold(
                body: CatalogProductListView(request: _search),
              ),
            ),
            GoRoute(
              path: '/product/42',
              builder: (_, _) => const Scaffold(body: Text('Opened jacket')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mobileAnalyticsProvider.overrideWithValue(_Analytics()),
              catalogRepositoryProvider.overrideWithValue(repo),
              catalogFilterBrandsProvider.overrideWith((_) async => const []),
              sharedProductCardProvider.overrideWithValue(null),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();
        final grid = tester.widget<CatalogProductGrid>(
          find.byType(CatalogProductGrid),
        );
        expect(grid.items.single.id, 42);
        expect(repo.requested, [42]);
        expect(cache.urls, isEmpty);
        expect(repo.productDetailCalls, 0);
        if (editing) {
          tester
                  .widget<TextField>(find.byType(TextField).first)
                  .controller!
                  .text =
              'other';
        }
        repo.variations.complete(_rows);
        await tester.pumpAndSettle();
        expect(
          cache.urls,
          editing
              ? isEmpty
              : [
                  'https://img.invalid/brown-small.jpg',
                  'https://img.invalid/burgundy-small.jpg',
                ],
        );
        grid.onTap(0)!();
        await tester.pumpAndSettle();
        expect(find.text('Opened jacket'), findsOneWidget);
        expect(repo.requested, [42]);
        expect(tester.takeException(), isNull);
      },
    );
  }

  test(
    'partial, multiple, restored and non-search results do not warm',
    () async {
      const snapshot = CatalogPage<CatalogProduct>(
        items: [_product],
        page: 1,
        perPage: 20,
        totalItems: 1,
        totalPages: 1,
        fromSnapshot: true,
      );
      for (final entry in [
        (request: _search, page: snapshot),
        (request: _search, page: catalogPage([_product, wishlistProductOne])),
        (request: _search, page: catalogPage([wishlistProductOne])),
        (
          request: const CatalogProductListRequest(
            searchOnly: true,
            search: 'jk',
          ),
          page: catalogPage([_product]),
        ),
        (
          request: const CatalogProductListRequest(search: 'JK42'),
          page: catalogPage([_product]),
        ),
      ]) {
        final repo = _Repository(page: entry.page)..variations.complete(_rows);
        final list = controller(repo, entry.request);
        await list.loadInitial();
        expect(await list.takeSearchColorThumbnails(), isEmpty);
        expect(repo.requested, isEmpty);
      }
    },
  );

  test(
    'no duplicate reads, third color, full-size or insecure warm paths',
    () async {
      final repo = _Repository();
      final list = controller(repo);
      await list.loadInitial();
      final pending = list.takeSearchColorThumbnails();
      expect(await list.takeSearchColorThumbnails(), isEmpty);
      repo.variations.complete([
        _row(1, 'red'),
        _row(2, 'brown', thumb: 'https://img.invalid/brown.jpg'),
        _row(3, 'burgundy', thumb: 'http://img.invalid/small.jpg'),
      ]);
      expect(await pending, isEmpty);
      await list.loadInitial(refresh: true);
      expect(await list.takeSearchColorThumbnails(), isEmpty);
      expect(repo.requested, [42]);
    },
  );

  test('a queued source refresh can prepare the fresh result once', () async {
    final repo = _Repository()..variations.complete(_rows);
    final first = Completer<CatalogPage<CatalogProduct>>();
    repo.onGetProducts = (_) => repo.productQueries.length == 1
        ? first.future
        : Future.value(catalogPage([_product]));
    final list = controller(repo);
    final initial = list.loadInitial();
    final refreshed = list.refreshSourceData();
    first.complete(catalogPage([_product]));
    await initial;
    await refreshed;
    expect(repo.productQueries, hasLength(2));
    expect(await list.takeSearchColorThumbnails(), hasLength(2));
    await list.refreshSourceData();
    expect(await list.takeSearchColorThumbnails(), isEmpty);
    expect(repo.requested, [42]);
  });

  test('changed query abandons late image results', () async {
    final repo = _Repository();
    final list = controller(repo);
    await list.loadInitial();
    final pending = list.takeSearchColorThumbnails();
    await list.submitSearch('different');
    repo.variations.complete(_rows);
    expect(await pending, isEmpty);
    expect(repo.requested, [42]);
  });

  test('optional variation failure keeps the search result usable', () async {
    final repo = _Repository();
    final list = controller(repo);
    await list.loadInitial();
    final pending = list.takeSearchColorThumbnails();
    repo.variations.completeError(StateError('offline'));
    expect(await pending, isEmpty);
    expect(list.state.error, isNull);
    expect(list.state.items.single.id, 42);
    expect(repo.productDetailCalls, 0);
  });
}
