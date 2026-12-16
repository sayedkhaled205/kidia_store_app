import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_attribute.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_filter_data.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_variation.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_category_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';

void main() {
  test(
    'scope changes hide old cards and reject late pages and filters',
    () async {
      const small = CatalogSizeOption(
        taxonomy: 'pa_size',
        term: 's',
        label: 'Small',
      );
      final paging = Completer<CatalogPage<CatalogProduct>>();
      final filtered = Completer<CatalogPage<CatalogProduct>>();
      final sorted = Completer<CatalogPage<CatalogProduct>>();
      final repository = _FakeCatalogRepository(
        products: (q) async {
          if (q.page > 1) return paging.future;
          if (q.sort == CatalogSort.priceLowToHigh) return sorted.future;
          if (q.attributes.isNotEmpty) return filtered.future;
          return CatalogPage<CatalogProduct>(
            items: [_product(1)],
            page: 1,
            perPage: q.perPage,
            totalItems: null,
            totalPages: null,
            cursorPagination: true,
            cursorHasNextPage: true,
          );
        },
      );
      final controller = CatalogProductListController(
        repository,
        request: const CatalogProductListRequest(),
      );
      addTearDown(controller.dispose);
      await controller.loadInitial();
      final more = controller.loadMore();
      expect(controller.state.isLoadingMore, isTrue);
      final changes = <CatalogProductListState>[];
      controller.addListener(() => changes.add(controller.state));
      final apply = controller.applySize(small);
      expect(changes.single.filters.sizes, [small]);
      expect(changes.single.items, isEmpty);
      expect(changes.single.page, 0);
      expect(changes.single.totalItems, 0);
      expect(changes.single.cursorPagination, isFalse);
      expect(changes.single.hasNextPage, isFalse);
      expect(changes.single.isLoadingMore, isFalse);
      expect(changes.single.isInitialLoading, isTrue);
      await controller.loadMore();
      await controller.applySize(small);
      expect(repository.productQueries, hasLength(3));
      paging.complete(
        _page(repository.productQueries[1], items: [_product(2)]),
      );
      await more;
      expect(controller.state.items, isEmpty);

      final sort = controller.changeSort(CatalogSort.priceLowToHigh);
      expect(repository.productQueries.last.attributes.single.terms, ['s']);
      expect(controller.state.items, isEmpty);
      sorted.complete(
        _page(repository.productQueries.last, items: [_product(4)]),
      );
      await sort;
      filtered.complete(
        _page(repository.productQueries[2], items: [_product(3)]),
      );
      await apply;
      expect(controller.state.items.single.id, 4);
      expect(controller.state.isInitialLoading, isFalse);
      expect(controller.state.error, isNull);
    },
  );

  test(
    'same-query refresh keeps results while a new sort hides them',
    () async {
      final refresh = Completer<CatalogPage<CatalogProduct>>();
      final sort = Completer<CatalogPage<CatalogProduct>>();
      var reads = 0;
      final repository = _FakeCatalogRepository(
        products: (q) async {
          if (++reads == 1) {
            return _page(q, items: [_product(1)], totalItems: 5, totalPages: 2);
          }
          return reads == 2 ? refresh.future : sort.future;
        },
      );
      final controller = CatalogProductListController(
        repository,
        request: const CatalogProductListRequest(),
      );
      addTearDown(controller.dispose);
      await controller.loadInitial();
      final refreshing = controller.loadInitial(refresh: true);
      expect(controller.state.isRefreshing, isTrue);
      expect(controller.state.items.single.id, 1);
      expect(controller.state.totalItems, 5);
      refresh.completeError(StateError('offline'));
      await refreshing;
      expect(controller.state.items.single.id, 1);
      expect(controller.state.error, isNotNull);
      final sorting = controller.changeSort(CatalogSort.priceLowToHigh);
      expect(controller.state.error, isNull);
      expect(controller.state.items, isEmpty);
      expect(controller.state.totalItems, 0);
      expect(controller.state.isInitialLoading, isTrue);
      sort.complete(
        _page(repository.productQueries.last, items: [_product(2)]),
      );
      await sorting;
      expect(controller.state.items.single.id, 2);
      expect(controller.state.isInitialLoading, isFalse);
    },
  );

  test(
    'live-refresh facets survive paging without replacing the active page',
    () async {
      final filters = Completer<CatalogFilterData>();
      var refreshed = false;
      final repository = _FakeCatalogRepository(
        products: (q) async =>
            _page(q, items: [_product(q.page)], totalPages: 2, totalItems: 2),
        filters: (_) => refreshed
            ? filters.future
            : Future.value(const CatalogFilterData()),
      );
      final controller = CatalogProductListController(
        repository,
        request: const CatalogProductListRequest(pageSize: 1),
      );
      addTearDown(controller.dispose);
      await controller.loadInitial();
      refreshed = true;
      final refresh = controller.refreshSourceData();
      await Future<void>.delayed(Duration.zero);
      await controller.loadPage(2);
      filters.complete(
        const CatalogFilterData(
          availableSizes: [
            CatalogSizeOption(taxonomy: 'pa_size', term: 's', label: 'Small'),
          ],
        ),
      );
      await refresh;
      expect(controller.state.page, 2);
      expect(controller.state.items.single.id, 2);
      expect(controller.state.availableSizes.single.label, 'Small');
    },
  );

  test(
    'live refresh displays fresh products before optional filter metadata',
    () async {
      final filters = Completer<CatalogFilterData>();
      var refreshed = false;
      final repository = _FakeCatalogRepository(
        products: (q) async =>
            _page(q, items: [_product(refreshed ? 2 : 1, withSizes: true)]),
        filters: (_) => refreshed
            ? filters.future
            : Future.value(const CatalogFilterData()),
      );
      final controller = CatalogProductListController(
        repository,
        request: const CatalogProductListRequest(),
      );
      addTearDown(controller.dispose);
      await controller.loadInitial();
      refreshed = true;
      final refresh = controller.refreshSourceData();
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.items.single.id, 2);
      expect(controller.state.isRefreshing, false);
      expect(controller.state.availableSizes, isEmpty);
      filters.complete(
        const CatalogFilterData(
          availableSizes: [
            CatalogSizeOption(taxonomy: 'pa_size', term: 's', label: 'Small'),
          ],
        ),
      );
      await refresh;
      expect(controller.state.availableSizes.single.label, 'Small');
    },
  );

  test('late live-refresh filters cannot overwrite a newer search', () async {
    final filters = Completer<CatalogFilterData>();
    var refreshed = false;
    final repository = _FakeCatalogRepository(
      products: (q) async =>
          _page(q, items: [_product(q.search == 'new' ? 3 : 1)]),
      filters: (q) => refreshed && q.search != 'new'
          ? filters.future
          : Future.value(const CatalogFilterData(availableSizes: [])),
    );
    final controller = CatalogProductListController(
      repository,
      request: const CatalogProductListRequest(),
    );
    addTearDown(controller.dispose);
    await controller.loadInitial();
    refreshed = true;
    final refresh = controller.refreshSourceData();
    await Future<void>.delayed(Duration.zero);
    await controller.submitSearch('new');
    filters.complete(
      const CatalogFilterData(
        availableSizes: [
          CatalogSizeOption(taxonomy: 'pa_size', term: 'old', label: 'Old'),
        ],
      ),
    );
    await refresh;
    expect(controller.state.items.single.id, 3);
    expect(controller.state.availableSizes, isEmpty);
  });

  test('overlapping live refreshes share one successor after facets', () async {
    final refreshProducts = Completer<CatalogPage<CatalogProduct>>();
    final refreshFilters = Completer<CatalogFilterData>();
    var productReads = 0;
    final repository = _FakeCatalogRepository(
      products: (query) {
        productReads++;
        return productReads == 2
            ? refreshProducts.future
            : Future.value(_page(query, items: [_product(productReads)]));
      },
      filters: (_) => productReads == 2
          ? refreshFilters.future
          : Future.value(const CatalogFilterData()),
    );
    final controller = CatalogProductListController(
      repository,
      request: const CatalogProductListRequest(),
    );
    addTearDown(controller.dispose);
    await controller.loadInitial();
    await Future<void>.delayed(Duration.zero);

    var reentered = false;
    Future<void>? notifiedRefresh;
    controller.addListener(() {
      if (controller.state.isRefreshing && !reentered) {
        reentered = true;
        notifiedRefresh = controller.refreshSourceData();
      }
    });

    final first = controller.refreshSourceData();
    await Future<void>.delayed(Duration.zero);
    expect(productReads, 2);
    expect(notifiedRefresh, isNotNull);
    final second = controller.refreshSourceData();
    final third = controller.refreshSourceData();
    expect(second, same(notifiedRefresh));
    expect(third, same(second));
    expect(first, isNot(same(second)));

    refreshProducts.complete(
      _page(repository.productQueries.last, items: [_product(2)]),
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.state.items.single.id, 2);
    expect(productReads, 2);
    refreshFilters.complete(const CatalogFilterData());

    await first;
    await Future.wait([second, third]);
    expect(productReads, 3);
    expect(controller.state.items.single.id, 3);
  });

  test('live refresh lets active manual paging finish first', () async {
    final requestedPage = Completer<CatalogPage<CatalogProduct>>();
    final repository = _FakeCatalogRepository(
      products: (query) {
        if (query.page == 2 && !requestedPage.isCompleted) {
          return requestedPage.future;
        }
        return Future.value(
          _page(query, items: [_product(query.page)], totalPages: 2),
        );
      },
    );
    final controller = CatalogProductListController(
      repository,
      request: const CatalogProductListRequest(pageSize: 1),
    );
    addTearDown(controller.dispose);
    await controller.loadInitial();

    final paging = controller.loadPage(2);
    final refresh = controller.refreshSourceData();
    await Future<void>.delayed(Duration.zero);
    expect(repository.productQueries.map((query) => query.page), [1, 2]);
    expect(controller.state.isInitialLoading, isTrue);
    requestedPage.complete(
      _page(
        repository.productQueries.last,
        items: [_product(2)],
        totalPages: 2,
      ),
    );
    await paging;
    await refresh;

    expect(repository.productQueries.map((query) => query.page), [1, 2, 2]);
    expect(controller.state.page, 2);
    expect(controller.state.items.single.id, 2);
  });

  test('empty catalog source replays wait for their own metadata', () async {
    final filters = Completer<CatalogFilterData>();
    var replay = false;
    final repository = _FakeCatalogRepository(
      products: (query) async => _page(query, items: [], totalItems: 0),
      filters: (_) =>
          replay ? filters.future : Future.value(const CatalogFilterData()),
    );
    final controller = CatalogProductListController(
      repository,
      request: const CatalogProductListRequest(),
    );
    addTearDown(controller.dispose);
    await controller.loadInitial();
    await Future<void>.delayed(Duration.zero);

    replay = true;
    final first = controller.refreshSourceData();
    await Future<void>.delayed(Duration.zero);
    final second = controller.refreshSourceData();
    await Future<void>.delayed(Duration.zero);
    expect(repository.productQueries, hasLength(2));

    filters.complete(const CatalogFilterData(minimumPriceMinor: '50'));
    await Future.wait([first, second]);
    expect(repository.productQueries, hasLength(3));
    expect(controller.state.filterData?.minimumPriceMinor, '50');
  });

  group('CatalogProductListController', () {
    test(
      'first category overlaps a single size read behind the cards request',
      () async {
        final calls = <String>[];
        final products = Completer<CatalogPage<CatalogProduct>>();
        final facets = Completer<CatalogFilterData>();
        final repository = _FakeCatalogRepository(
          products: (query) {
            calls.add('cards');
            return products.future;
          },
          filters: (query) {
            calls.add('sizes');
            expect(query.categoryIds, [7]);
            return facets.future;
          },
        );
        final controller = CatalogProductListController(
          repository,
          request: const CatalogProductListRequest(categoryId: 7),
        );
        addTearDown(controller.dispose);
        final loading = controller.loadInitial();
        await Future<void>.delayed(Duration.zero);
        expect(calls, ['cards', 'sizes']);
        expect(controller.state.items, isEmpty);
        products.complete(
          _page(repository.productQueries.single, items: [_product(10)]),
        );
        await loading;
        expect(controller.state.items.single.id, 10);
        expect(controller.state.filterData, isNull);
        facets.complete(const CatalogFilterData(minimumPriceMinor: '50'));
        await Future<void>.delayed(Duration.zero);
        expect(controller.state.filterData?.minimumPriceMinor, '50');
        expect(calls, ['cards', 'sizes']);
      },
    );

    test(
      'initial products publish before optional facets are requested',
      () async {
        final products = Completer<CatalogPage<CatalogProduct>>();
        final filters = Completer<CatalogFilterData>();
        final visibleIdsAtFacetRequests = <List<int>>[];
        late final CatalogProductListController controller;
        final repository = _FakeCatalogRepository(
          products: (_) => products.future,
          filters: (_) {
            visibleIdsAtFacetRequests.add(
              controller.state.items.map((product) => product.id).toList(),
            );
            return filters.future;
          },
        );
        controller = CatalogProductListController(
          repository,
          request: const CatalogProductListRequest(collection: 'sale'),
        );
        addTearDown(controller.dispose);

        final loading = controller.loadInitial();
        expect(visibleIdsAtFacetRequests, isEmpty);
        expect(repository.productQueries.single.onSale, isTrue);
        products.complete(
          _page(repository.productQueries.single, items: [_product(10)]),
        );
        await loading;
        expect(visibleIdsAtFacetRequests, [
          [10],
        ]);
        expect(controller.state.items.single.id, 10);
        expect(controller.state.filterData, isNull);

        filters.complete(const CatalogFilterData(minimumPriceMinor: '50'));
        await Future<void>.delayed(Duration.zero);
        expect(controller.state.filterData?.minimumPriceMinor, '50');
      },
    );
    test('failed initial products skip facets and retry starts them', () async {
      var attempts = 0;
      var filterRequests = 0;
      final repository = _FakeCatalogRepository(
        products: (query) async {
          if (++attempts == 1) throw StateError('Products unavailable');
          return _page(query, items: [_product(10)]);
        },
        filters: (_) async {
          filterRequests++;
          return const CatalogFilterData(minimumPriceMinor: '50');
        },
      );
      final controller = CatalogProductListController(
        repository,
        request: const CatalogProductListRequest(),
      );
      addTearDown(controller.dispose);

      await controller.loadInitial();
      expect(controller.state.error, isA<StateError>());
      expect(filterRequests, 0);

      await controller.loadInitial();
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.error, isNull);
      expect(controller.state.items.single.id, 10);
      expect(filterRequests, 1);
      expect(controller.state.filterData?.minimumPriceMinor, '50');
    });

    test(
      'failed facets keep products usable without inventing stock choices',
      () async {
        final repository = _FakeCatalogRepository(
          products: (q) async => _page(
            q,
            items: [_product(q.page, withSizes: true)],
            totalPages: 2,
            totalItems: 2,
          ),
          filters: (q) async => throw StateError('Metadata unavailable'),
        );
        final controller = CatalogProductListController(
          repository,
          request: const CatalogProductListRequest(),
        );
        addTearDown(controller.dispose);
        await controller.loadInitial();
        await Future<void>.delayed(Duration.zero);
        expect(controller.state.items, isNotEmpty);
        expect(controller.state.availableSizes, isEmpty);
        await controller.loadMore();
        expect(controller.state.availableSizes, isEmpty);
      },
    );
    for (final options in <List<CatalogSizeOption>>[
      const [],
      const [CatalogSizeOption(taxonomy: 'pa_size', term: 's', label: 'Small')],
    ]) {
      test(
        'stock-aware sizes replace parent terms and survive paging (${options.length})',
        () async {
          final pending = Completer<CatalogFilterData>();
          final repository = _FakeCatalogRepository(
            products: (q) async => _page(
              q,
              items: [_product(q.page, withSizes: true)],
              totalPages: 2,
              totalItems: 2,
            ),
            filters: (q) => pending.future,
          );
          final controller = CatalogProductListController(
            repository,
            request: const CatalogProductListRequest(),
          );
          addTearDown(controller.dispose);
          await controller.loadInitial();
          expect(controller.state.items, isNotEmpty);
          expect(controller.state.availableSizes, isEmpty);
          pending.complete(CatalogFilterData(availableSizes: options));
          await Future<void>.delayed(Duration.zero);
          expect(controller.state.availableSizes, options);
          await controller.loadMore();
          expect(controller.state.availableSizes, options);
        },
      );
    }
    test(
      'size choices only exclude their own selection from the active scope',
      () async {
        const small = CatalogSizeOption(
          taxonomy: 'pa_size',
          term: 's',
          label: 'Small',
        );
        const large = CatalogSizeOption(
          taxonomy: 'pa_size',
          term: 'l',
          label: 'Large',
        );
        const blue = CatalogSizeOption(
          taxonomy: 'pa_color',
          term: 'blue',
          label: 'Blue',
        );
        const red = CatalogSizeOption(
          taxonomy: 'pa_color',
          term: 'red',
          label: 'Red',
        );
        final facetQueries = <CatalogProductQuery>[];
        final pending = Completer<CatalogFilterData>();
        final repository = _FakeCatalogRepository(
          products: (q) async => _page(q, items: [_product(1)]),
          filters: (q) {
            facetQueries.add(q);
            if (facetQueries.length == 1) {
              return Future.value(
                const CatalogFilterData(availableSizes: [small, large]),
              );
            }
            return pending.future;
          },
        );
        final controller = CatalogProductListController(
          repository,
          request: const CatalogProductListRequest(
            categoryId: 7,
            search: 'winter',
            initialFilters: CatalogProductFilters(
              onSaleOnly: true,
              minimumPriceMinor: '700',
              brandId: 9,
              colors: [blue],
            ),
          ),
        );
        addTearDown(controller.dispose);
        await controller.loadInitial();
        await Future<void>.delayed(Duration.zero);
        expect(controller.state.availableSizes, [small, large]);
        await controller.applySize(small);
        expect(controller.state.availableSizes, [small, large]);
        expect(controller.state.filters.sizes, [small]);
        expect(
          repository.productQueries.last.attributes.map((a) => a.taxonomy),
          ['pa_size', 'pa_color'],
        );
        final sizeFacet = facetQueries.last;
        expect(sizeFacet.attributes.single.taxonomy, 'pa_color');
        expect(sizeFacet.attributes.single.terms, ['blue']);
        expect(sizeFacet.categoryIds, [7]);
        expect(sizeFacet.brandIds, [9]);
        expect(sizeFacet.search, 'winter');
        expect(sizeFacet.onSale, isTrue);
        expect(sizeFacet.minimumPriceMinor, '700');

        final newColor = controller.applyColor(red);
        expect(controller.state.availableSizes, isEmpty);
        await newColor;
        expect(facetQueries.last.attributes.single.terms, ['red']);
        pending.complete(const CatalogFilterData(availableSizes: []));
        await Future<void>.delayed(Duration.zero);
        expect(controller.state.availableSizes, isEmpty);
      },
    );
    test('side panel asks only for displayed metadata', () async {
      final source = _FilterOptionsRepository();
      final controller = CatalogProductListController(
        source,
        request: const CatalogProductListRequest(),
      );
      addTearDown(controller.dispose);
      await controller.loadFilterOptions();
      expect(source.includeAttributes, false);
      expect(source.productQueries, isEmpty);
    });
    test('late old search cannot restore stale choices', () async {
      final pending = Completer<CatalogPage<CatalogProduct>>();
      final facetSearches = <String>[];
      final repository = _FakeCatalogRepository(
        products: (q) => q.search == 'old'
            ? pending.future
            : Future.value(_page(q, items: [_product(2)])),
        filters: (q) async {
          facetSearches.add(q.search);
          return const CatalogFilterData();
        },
      );
      final controller = CatalogProductListController(
        repository,
        request: const CatalogProductListRequest(searchOnly: true),
      );
      addTearDown(controller.dispose);
      final old = controller.submitSearch('old');
      await controller.submitSearch('new');
      pending.complete(
        _page(
          repository.productQueries.first,
          items: [_product(1, withSizes: true)],
        ),
      );
      await old;
      expect(controller.state.items.single.id, 2);
      expect(controller.state.availableSizes, isEmpty);
      expect(controller.state.availableColors, isEmpty);
      expect(facetSearches, ['new']);
    });
    test('new search drops old choices and empty search stays idle', () async {
      final repository = _FakeCatalogRepository(
        products: (q) async =>
            _page(q, items: [_product(1, withSizes: q.search == 'old')]),
      );
      final controller = CatalogProductListController(
        repository,
        request: const CatalogProductListRequest(searchOnly: true),
      );
      addTearDown(controller.dispose);
      await controller.submitSearch('old');
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.availableSizes, isNotEmpty);
      expect(controller.state.availableColors, isNotEmpty);
      await controller.submitSearch('new');
      expect(controller.state.availableSizes, isEmpty);
      expect(controller.state.availableColors, isEmpty);
      await controller.submitSearch('old');
      final calls = repository.productQueries.length;
      await controller.submitSearch('');
      expect(controller.state.availableSizes, isEmpty);
      expect(controller.state.availableColors, isEmpty);
      expect(repository.productQueries.length, calls);
    });
    test(
      'general filters clear choices while size and sort preserve them',
      () async {
        final repository = _FakeCatalogRepository(
          products: (q) async =>
              _page(q, items: [_product(1, withSizes: q.brandIds.isEmpty)]),
        );
        final controller = CatalogProductListController(
          repository,
          request: const CatalogProductListRequest(),
        );
        addTearDown(controller.dispose);
        await controller.loadInitial();
        await Future<void>.delayed(Duration.zero);
        final sizes = controller.state.availableSizes;
        await controller.applySize(sizes.first);
        expect(controller.state.availableSizes, sizes);
        await controller.changeSort(CatalogSort.priceLowToHigh);
        expect(controller.state.availableSizes, sizes);
        await controller.applyFilters(const CatalogProductFilters(brandId: 7));
        expect(controller.state.availableSizes, isEmpty);
        expect(controller.state.availableColors, isEmpty);
      },
    );
    test(
      'products appear before slow filters and filters survive paging',
      () async {
        final filters = Completer<CatalogFilterData>();
        final repository = _FakeCatalogRepository(
          products: (q) async =>
              _page(q, items: [_product(q.page)], totalItems: 2, totalPages: 2),
          filters: (_) => filters.future,
        );
        final controller = CatalogProductListController(
          repository,
          request: const CatalogProductListRequest(),
        );
        addTearDown(controller.dispose);
        final loading = controller.loadInitial();
        await Future<void>.delayed(Duration.zero);
        expect(controller.state.isInitialLoading, false);
        expect(controller.state.items.single.id, 1);
        await loading;
        await controller.loadPage(2);
        filters.complete(const CatalogFilterData(maximumPriceMinor: '500'));
        await Future<void>.delayed(Duration.zero);
        expect(controller.state.items.single.id, 2);
        expect(controller.state.filterData?.maximumPriceMinor, '500');
      },
    );
    test(
      'old filters and failed filters cannot overwrite new category products',
      () async {
        final pending = <int, Completer<CatalogFilterData>>{};
        final repository = _FakeCatalogRepository(
          products: (q) async => _page(
            q,
            items: [_product(q.categoryIds.single)],
            totalItems: 1,
            totalPages: 1,
          ),
          filters: (q) =>
              (pending[q.categoryIds.single] = Completer<CatalogFilterData>())
                  .future,
        );
        final controller = CatalogProductListController(
          repository,
          request: const CatalogProductListRequest(categoryId: 7),
        );
        addTearDown(controller.dispose);
        await controller.loadInitial();
        await controller.selectChildCategory(8);
        pending[8]!.complete(const CatalogFilterData(maximumPriceMinor: '800'));
        await Future<void>.delayed(Duration.zero);
        pending[7]!.complete(const CatalogFilterData(maximumPriceMinor: '700'));
        await Future<void>.delayed(Duration.zero);
        expect(controller.state.filterData?.maximumPriceMinor, '800');
        await controller.selectChildCategory(9);
        pending[9]!.completeError(StateError('unavailable'));
        await Future<void>.delayed(Duration.zero);
        expect(controller.state.items.single.id, 9);
        expect(controller.state.error, isNull);
        expect(controller.state.filterData, isNull);
      },
    );
    test('finishing optional filters after disposal is harmless', () async {
      final filters = Completer<CatalogFilterData>();
      final controller = CatalogProductListController(
        _FakeCatalogRepository(filters: (_) => filters.future),
        request: const CatalogProductListRequest(),
      );
      await controller.loadInitial();
      controller.dispose();
      filters.complete(const CatalogFilterData());
      await Future<void>.delayed(Duration.zero);
    });
    test(
      'child selection retains filters and sort across paging and reset',
      () async {
        final repository = _FakeCatalogRepository(
          products: (q) async => _page(
            q,
            items: [_product(q.categoryIds.single * 10 + q.page)],
            totalItems: 3,
            totalPages: 3,
          ),
        );
        final controller = CatalogProductListController(
          repository,
          request: const CatalogProductListRequest(categoryId: 7, pageSize: 1),
        );
        addTearDown(controller.dispose);
        await controller.applyFilters(
          const CatalogProductFilters(onSaleOnly: true),
        );
        await controller.changeSort(CatalogSort.priceLowToHigh);
        await controller.selectChildCategory(8);
        expect(controller.state.selectedChildCategoryId, 8);
        expect(controller.state.page, 1);
        expect(repository.productQueries.last.categoryIds, [8]);
        expect(repository.productQueries.last.onSale, true);
        expect(repository.productQueries.last.sort, CatalogSort.priceLowToHigh);
        await controller.loadMore();
        expect(controller.state.items.map((p) => p.id), [81, 82]);
        await controller.selectChildCategory(9);
        expect(controller.state.items.map((p) => p.id), [91]);
        expect(controller.state.page, 1);
        await controller.selectChildCategory(null);
        expect(controller.state.selectedChildCategoryId, isNull);
        expect(controller.state.items.map((p) => p.id), [71]);
        expect(controller.state.filters.onSaleOnly, true);
      },
    );
    test(
      'rapid child changes ignore older responses and allow retry',
      () async {
        final pending = <int, Completer<CatalogPage<CatalogProduct>>>{};
        final repository = _FakeCatalogRepository(
          products: (q) => (pending[q.categoryIds.single] = Completer()).future,
        );
        final controller = CatalogProductListController(
          repository,
          request: const CatalogProductListRequest(categoryId: 7),
        );
        addTearDown(controller.dispose);
        final first = controller.selectChildCategory(8);
        final second = controller.selectChildCategory(9);
        pending[9]!.completeError(StateError('temporary failure'));
        await second;
        expect(controller.state.error, isNotNull);
        final retry = controller.loadInitial();
        pending[9]!.complete(
          _page(
            repository.productQueries.last,
            items: [_product(9)],
            totalItems: 1,
            totalPages: 1,
          ),
        );
        await retry;
        pending[8]!.complete(
          _page(
            repository.productQueries.first,
            items: [_product(8)],
            totalItems: 1,
            totalPages: 1,
          ),
        );
        await first;
        expect(controller.state.selectedChildCategoryId, 9);
        expect(controller.state.items.single.id, 9);
        expect(controller.state.error, isNull);
      },
    );
    test('tag filters retain the category and attribute selections', () async {
      final repository = _FakeCatalogRepository(
        products: (query) async =>
            _page(query, items: [_product(1)], totalItems: 1, totalPages: 1),
      );
      final controller = CatalogProductListController(
        repository,
        request: const CatalogProductListRequest(categoryId: 7),
      );
      addTearDown(controller.dispose);
      await controller.applyFilters(
        const CatalogProductFilters(
          tags: [CatalogTagOption(id: 124, label: 'Trousers')],
          sizes: [
            CatalogSizeOption(taxonomy: 'pa_size', term: '4y', label: '4Y'),
          ],
          minimumPriceMinor: '1000',
        ),
      );
      final query = repository.productQueries.last;
      expect(query.toStoreApiQuery()['tag'], '124');
      expect(query.categoryIds, [7]);
      expect(query.attributes.single.terms, ['4y']);
      expect(query.minimumPriceMinor, '1000');
      await controller.applyColors(const [
        CatalogSizeOption(taxonomy: 'pa_color', term: 'blue', label: 'Blue'),
      ]);
      expect(repository.productQueries.last.tagIds, [124]);
      expect(repository.productQueries.last.attributes.length, 2);
      // Optional metadata is not fabricated or sent to unsupported transports.
      expect((await controller.loadFilterOptions()).tags, isEmpty);
    });

    test('a tag route keeps the same tag through paging and filters', () async {
      final filterQueries = <CatalogProductQuery>[];
      final repository = _FakeCatalogRepository(
        products: (query) async =>
            _page(query, items: [_product(query.page)], totalPages: 2),
        filters: (query) async {
          filterQueries.add(query);
          return const CatalogFilterData();
        },
      );
      final controller = CatalogProductListController(
        repository,
        request: const CatalogProductListRequest(tagId: 124, title: 'Trousers'),
      );
      addTearDown(controller.dispose);

      await controller.loadInitial();
      await controller.loadMore();
      expect(repository.productQueries.last.page, 2);
      await controller.applyFilters(
        const CatalogProductFilters(
          minimumPriceMinor: '1000',
          tags: [CatalogTagOption(id: 220, label: 'Different tag')],
        ),
      );
      expect(controller.state.filters.tags, isEmpty);
      expect(repository.productQueries.last.minimumPriceMinor, '1000');
      await controller.applyFilters(const CatalogProductFilters());
      await controller.changeSort(CatalogSort.priceLowToHigh);
      await controller.submitSearch('blue');
      expect(repository.productQueries.last.search, 'blue');
      expect(repository.productQueries.last.sort, CatalogSort.priceLowToHigh);
      expect(
        repository.productQueries.map((query) => query.tagIds),
        everyElement([124]),
      );
      expect(filterQueries, isNotEmpty);
      expect(filterQueries.map((query) => query.tagIds), everyElement([124]));
    });

    test('restored filters cannot replace the route tag or its title', () {
      final controller = CatalogProductListController(
        _FakeCatalogRepository(),
        request: const CatalogProductListRequest(
          title: 'Other collection',
          initialFilters: CatalogProductFilters(
            tags: [CatalogTagOption(id: 220, label: 'Different tag')],
          ),
        ),
      );
      addTearDown(controller.dispose);

      final restored = CatalogPageState.restore(
        CatalogPageState.encode(controller),
        const CatalogProductListRequest(tagId: 124, title: 'Trousers'),
      );
      expect(restored.tagId, 124);
      expect(restored.title, 'Trousers');
      expect(restored.initialFilters.tags, isEmpty);
    });
    test(
      'notification offers destination requests only sale products',
      () async {
        final repository = _FakeCatalogRepository(
          products: (query) async =>
              _page(query, items: [_product(1)], totalItems: 1, totalPages: 1),
        );
        final controller = CatalogProductListController(
          repository,
          request: const CatalogProductListRequest(collection: 'sale'),
        );
        await controller.loadInitial();
        expect(repository.productQueries.single.onSale, isTrue);
        expect(controller.state.items.single.id, 1);
        controller.dispose();
      },
    );

    test(
      'loads the first page then appends a deduplicated next page',
      () async {
        final _FakeCatalogRepository repository = _FakeCatalogRepository(
          products: (CatalogProductQuery query) async {
            if (query.page == 1) {
              return _page(
                query,
                items: <CatalogProduct>[_product(1), _product(2)],
                totalItems: 3,
                totalPages: 2,
              );
            }
            return _page(
              query,
              items: <CatalogProduct>[_product(2), _product(3)],
              totalItems: 3,
              totalPages: 2,
            );
          },
        );
        final CatalogProductListController controller =
            CatalogProductListController(
              repository,
              request: const CatalogProductListRequest(categoryId: 7),
            );

        final Future<void> initialLoad = controller.loadInitial();
        expect(controller.state.isInitialLoading, isTrue);
        await initialLoad;
        expect(
          controller.state.items.map((CatalogProduct item) => item.id),
          <int>[1, 2],
        );
        expect(repository.productQueries.single.categoryIds, <int>[7]);

        await controller.loadMore();

        expect(
          controller.state.items.map((CatalogProduct item) => item.id),
          <int>[1, 2, 3],
        );
        expect(repository.productQueries.last.page, 2);
        controller.dispose();
      },
    );

    test('loads any selected numbered page directly', () async {
      final _FakeCatalogRepository repository = _FakeCatalogRepository(
        products: (CatalogProductQuery query) async => _page(
          query,
          items: <CatalogProduct>[_product(query.page)],
          totalItems: 5,
          totalPages: 5,
        ),
      );
      final CatalogProductListController controller =
          CatalogProductListController(
            repository,
            request: const CatalogProductListRequest(),
          );

      await controller.loadInitial();
      await controller.loadPage(4);

      expect(repository.productQueries.last.page, 4);
      expect(controller.state.page, 4);
      expect(controller.state.items.single.id, 4);
      controller.dispose();
    });

    test('does not request the full catalog for an empty search', () async {
      final _FakeCatalogRepository repository = _FakeCatalogRepository();
      final CatalogProductListController controller =
          CatalogProductListController(
            repository,
            request: const CatalogProductListRequest(searchOnly: true),
          );

      await controller.loadInitial();
      expect(controller.isAwaitingSearch, isTrue);
      expect(repository.productQueries, isEmpty);

      await controller.submitSearch(' jacket ');
      expect(controller.isAwaitingSearch, isFalse);
      expect(repository.productQueries.single.search, 'jacket');
      controller.dispose();
    });

    test('rebuilds the query when sort and filters change', () async {
      final _FakeCatalogRepository repository = _FakeCatalogRepository();
      final CatalogProductListController controller =
          CatalogProductListController(
            repository,
            request: const CatalogProductListRequest(),
          );

      await controller.loadInitial();
      await controller.changeSort(CatalogSort.priceLowToHigh);
      await controller.applyFilters(
        const CatalogProductFilters(
          onSaleOnly: true,
          minimumPriceMinor: '1000',
          maximumPriceMinor: '9000',
          brandId: 18,
          brandLabel: 'Bonjor',
        ),
      );

      final CatalogProductQuery query = repository.productQueries.last;
      expect(query.sort, CatalogSort.priceLowToHigh);
      expect(query.stock, isEmpty);
      expect(query.brandIds, <int>[18]);
      expect(query.onSale, isTrue);
      expect(query.minimumPriceMinor, '1000');
      expect(query.maximumPriceMinor, '9000');
      controller.dispose();
    });

    test(
      'multiple sizes and colors use OR terms with AND across groups',
      () async {
        final repository = _FakeCatalogRepository();
        final controller = CatalogProductListController(
          repository,
          request: const CatalogProductListRequest(categoryId: 7),
        );
        await controller.loadInitial();
        const small = CatalogSizeOption(
          taxonomy: 'pa_size',
          term: 's',
          label: 'Small',
        );
        const medium = CatalogSizeOption(
          taxonomy: 'pa_size',
          term: 'm',
          label: 'Medium',
        );
        const red = CatalogSizeOption(
          taxonomy: 'pa_color',
          term: 'red',
          label: 'Red',
        );
        const blue = CatalogSizeOption(
          taxonomy: 'pa_color',
          term: 'blue',
          label: 'Blue',
        );
        await controller.applyFilters(
          const CatalogProductFilters(
            onSaleOnly: true,
            minimumPriceMinor: '1000',
            sizes: [small, medium],
            colors: [red, blue],
          ),
        );
        final query = repository.productQueries.last;
        expect(query.categoryIds, [7]);
        expect(query.attributes.first.terms, ['m', 's']);
        expect(query.attributes.last.terms, ['blue', 'red']);
        expect(query.toStoreApiQuery()['attribute_relation'], 'and');
        expect(query.toStoreApiQuery()['attributes[0][operator]'], 'in');
        expect(query.toStoreApiQuery()['attributes[1][slug]'], 'blue,red');
        expect(controller.state.filters.activeCount, 6);
        final before = repository.productQueries.length;
        await controller.applySizes([medium, small, small]);
        expect(repository.productQueries.length, before);
        await controller.applyColors([blue]);
        expect(repository.productQueries.last.attributes.last.terms, ['blue']);
        expect(controller.state.filters.sizes.length, 2);
        await controller.applySizes([]);
        expect(
          repository.productQueries.last.attributes.single.taxonomy,
          'pa_color',
        );
        expect(repository.productQueries.last.minimumPriceMinor, '1000');
        expect(repository.productQueries.last.onSale, true);
        controller.dispose();
      },
    );
    test(
      'color combines with size and preserves other filters when cleared',
      () async {
        final repository = _FakeCatalogRepository(
          products: (query) async => _page(
            query,
            items: [_product(1, withSizes: true)],
            totalItems: 1,
            totalPages: 1,
          ),
        );
        final controller = CatalogProductListController(
          repository,
          request: const CatalogProductListRequest(),
        );
        await controller.loadInitial();
        expect(controller.state.availableColors.single.term, 'blue');
        await controller.applyFilters(
          const CatalogProductFilters(
            onSaleOnly: true,
            minimumPriceMinor: '1000',
            maximumPriceMinor: '9000',
            brandId: 18,
          ),
        );
        await controller.applyColor(controller.state.availableColors.single);
        await Future<void>.delayed(Duration.zero);
        await controller.applySize(controller.state.availableSizes.last);
        var query = repository.productQueries.last;
        expect(query.attributes.map((a) => a.taxonomy), [
          'pa_size',
          'pa_color',
        ]);
        expect(query.attributes.last.terms, ['blue']);
        expect(query.brandIds, [18]);
        expect(query.onSale, true);
        expect(query.minimumPriceMinor, '1000');
        expect(query.maximumPriceMinor, '9000');
        expect(controller.state.filters.hasColor, true);
        await controller.applyColor(null);
        query = repository.productQueries.last;
        expect(query.attributes.single.taxonomy, 'pa_size');
        expect(controller.state.filters.hasColor, false);
        expect(query.brandIds, [18]);
        expect(query.onSale, true);
        controller.dispose();
      },
    );

    test(
      'discovers sizes and sends the selected size to WooCommerce',
      () async {
        final _FakeCatalogRepository repository = _FakeCatalogRepository(
          products: (CatalogProductQuery query) async => _page(
            query,
            items: <CatalogProduct>[_product(1, withSizes: true)],
            totalItems: 1,
            totalPages: 1,
          ),
        );
        final CatalogProductListController controller =
            CatalogProductListController(
              repository,
              request: const CatalogProductListRequest(),
            );

        await controller.loadInitial();
        await Future<void>.delayed(Duration.zero);
        expect(
          controller.state.availableSizes.map(
            (CatalogSizeOption item) => item.label,
          ),
          <String>['Medium', 'Small'],
        );

        await controller.applySize(controller.state.availableSizes.last);

        final CatalogAttributeFilter selected =
            repository.productQueries.last.attributes.single;
        expect(selected.taxonomy, 'pa_size');
        expect(selected.terms, <String>['s']);
        expect(controller.state.filters.hasSize, isTrue);
        controller.dispose();
      },
    );
  });
}

CatalogPage<CatalogProduct> _page(
  CatalogProductQuery query, {
  List<CatalogProduct> items = const <CatalogProduct>[],
  int totalItems = 0,
  int totalPages = 0,
}) {
  return CatalogPage<CatalogProduct>(
    items: items,
    page: query.page,
    perPage: query.perPage,
    totalItems: totalItems,
    totalPages: totalPages,
  );
}

CatalogProduct _product(int id, {bool withSizes = false}) {
  return CatalogProduct(
    id: id,
    name: 'Product $id',
    slug: 'product-$id',
    type: 'simple',
    prices: const CatalogMoney(
      currencyCode: 'USD',
      currencySymbol: r'$',
      currencyMinorUnit: 2,
      priceMinor: '2500',
    ),
    isInStock: true,
    attributes: withSizes
        ? const <CatalogProductAttribute>[
            CatalogProductAttribute(
              id: 2,
              name: 'Color',
              taxonomy: 'pa_color',
              hasVariations: true,
              terms: [CatalogAttributeTerm(id: 3, name: 'Blue', slug: 'blue')],
            ),
            CatalogProductAttribute(
              id: 1,
              name: 'Size',
              taxonomy: 'pa_size',
              hasVariations: true,
              terms: <CatalogAttributeTerm>[
                CatalogAttributeTerm(id: 1, name: 'Small', slug: 's'),
                CatalogAttributeTerm(id: 2, name: 'Medium', slug: 'm'),
              ],
            ),
          ]
        : const <CatalogProductAttribute>[],
  );
}

typedef _ProductsHandler =
    Future<CatalogPage<CatalogProduct>> Function(CatalogProductQuery query);

class _FakeCatalogRepository implements CatalogRepository {
  _FakeCatalogRepository({_ProductsHandler? products, this.filters})
    : _products =
          products ?? ((CatalogProductQuery query) async => _page(query));

  final _ProductsHandler _products;
  final Future<CatalogFilterData> Function(CatalogProductQuery)? filters;
  final List<CatalogProductQuery> productQueries = <CatalogProductQuery>[];

  @override
  Future<CatalogPage<CatalogProduct>> getProducts(CatalogProductQuery query) {
    productQueries.add(query);
    return _products(query);
  }

  @override
  Future<CatalogFilterData> getFilterData(
    CatalogProductQuery query, {
    Iterable<String> attributeTaxonomies = const <String>[],
  }) async {
    if (filters != null) return filters!(query);
    return const CatalogFilterData(
      minimumPriceMinor: '100',
      maximumPriceMinor: '10000',
    );
  }

  @override
  Future<CatalogPage<CatalogCategory>> getCategories(
    CatalogCategoryQuery query,
  ) async {
    return CatalogPage<CatalogCategory>(
      items: const <CatalogCategory>[],
      page: query.page,
      perPage: query.perPage,
      totalItems: 0,
      totalPages: 0,
    );
  }

  @override
  Future<CatalogProduct> getProduct(int productId) {
    throw UnimplementedError();
  }

  @override
  Future<List<CatalogVariation>> getVariations(int productId) async {
    return const <CatalogVariation>[];
  }
}

class _FilterOptionsRepository extends _FakeCatalogRepository
    implements CatalogFilterOptionsSource {
  bool? includeAttributes;
  @override
  Future<CatalogFilterOptions> getFilterOptions({
    bool includeAttributes = true,
  }) async {
    this.includeAttributes = includeAttributes;
    return const CatalogFilterOptions();
  }
}
