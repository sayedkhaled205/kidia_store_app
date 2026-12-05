import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_pagination_footer.dart';
import 'package:mobishop_store_app/features/home/data/models/home_block_model.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/kids_home_product_feed.dart';
import 'package:mobishop_store_app/shared/widgets/product/shared_product_card_provider.dart';

Map<String, dynamic> _query(Object? brand) => {
  'kind': 'products',
  'mode': 'brand',
  'brand_id': brand,
  'limit': 8,
  'sort': 'newest',
};

ProductGridBlock _block({
  Object? brand = 37,
  bool unified = true,
  String layout = 'grid',
  Map<String, dynamic>? query,
  Map<String, dynamic>? action,
}) =>
    HomeBlockModel.fromJson({
          'id': 'branded-products',
          'type': 'product_grid',
          'enabled': true,
          'data': {
            'source': 'brand',
            'limit': 'all',
            'layout': layout,
            'title': 'Selected brand',
            'show_view_all': true,
            'view_all_label': 'MORE',
            'view_all_action': action ?? {'type': 'brand', 'value': '$brand'},
            'catalog_query': query ?? _query(brand),
            'items': <dynamic>[],
            if (unified)
              'catalog_settings': {
                'products_per_page': 2,
                'pagination_mode': 'load_more',
                'show_cart': false,
                'show_wishlist': false,
              },
          },
        })
        as ProductGridBlock;

CatalogPage<CatalogProduct> _page(
  CatalogProductQuery query,
  List<int> ids, {
  int? brand = 37,
  bool more = false,
}) => CatalogPage(
  items: ids
      .map(
        (id) => CatalogProduct(
          id: id,
          name: 'Item $id',
          slug: 'item-$id',
          type: 'simple',
          isInStock: true,
          prices: const CatalogMoney(
            currencyCode: 'EGP',
            currencySymbol: 'EGP',
            currencyMinorUnit: 2,
            priceMinor: '2500',
          ),
          brands: brand == null
              ? const []
              : [
                  CatalogCategory(
                    id: brand,
                    name: 'Brand $brand',
                    slug: 'brand-$brand',
                  ),
                ],
        ),
      )
      .toList(),
  page: query.page,
  perPage: query.perPage,
  totalItems: null,
  totalPages: null,
  cursorPagination: true,
  cursorHasNextPage: more,
);

class _Repository implements CatalogRepository {
  final queries = <CatalogProductQuery>[];
  late Future<CatalogPage<CatalogProduct>> Function(CatalogProductQuery) fetch;
  @override
  Future<CatalogPage<CatalogProduct>> getProducts(CatalogProductQuery query) {
    queries.add(query);
    return fetch(query);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(
  WidgetTester tester,
  _Repository repository,
  ScrollController scroll,
  ProductGridBlock block, {
  ValueChanged<HomeAction>? onAction,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        catalogRepositoryProvider.overrideWithValue(repository),
        sharedProductCardProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            controller: scroll,
            child: KidsHomeProductFeed(
              block: block,
              scrollController: scroll,
              onAction: onAction ?? (_) {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('brand source respects a custom More destination on tap', (
    tester,
  ) async {
    final repository = _Repository()
      ..fetch = (query) async => _page(query, [1]);
    final scroll = ScrollController();
    HomeAction? action;
    await _pump(
      tester,
      repository,
      scroll,
      _block(action: {'type': 'category', 'value': '84'}),
      onAction: (value) => action = value,
    );
    await tester.pumpAndSettle();
    final more = find.byKey(
      const ValueKey('home-products-more-branded-products'),
    );
    await tester.ensureVisible(more);
    await tester.tap(more);
    expect(repository.queries.single.brandIds, [37]);
    expect(action?.type, 'category');
    expect(action?.value, '84');
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });
  testWidgets(
    'raw legacy brand packets retain the filter over automatic pages',
    (tester) async {
      final repository = _Repository()
        ..fetch = (query) async =>
            _page(query, query.page == 1 ? [1, 2] : [3], more: query.page == 1);
      final scroll = ScrollController();
      await _pump(tester, repository, scroll, _block(unified: false));
      await tester.pumpAndSettle();
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(repository.queries.map((query) => query.page), [1, 2]);
      expect(
        repository.queries.every(
          (query) =>
              query.brandIds.single == 37 && query.sort == CatalogSort.newest,
        ),
        isTrue,
      );
      expect(
        tester
            .widget<ProductGridBlockWidget>(find.byType(ProductGridBlockWidget))
            .block
            .items
            .map((item) => item.id),
        [1, 2, 3],
      );
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    },
  );
  for (final layout in ['grid', 'carousel']) {
    testWidgets('brand filter survives every $layout page and More action', (
      tester,
    ) async {
      final repository = _Repository()
        ..fetch = (query) async =>
            _page(query, query.page == 1 ? [1, 2] : [3], more: query.page == 1);
      final scroll = ScrollController();
      HomeAction? action;
      await _pump(
        tester,
        repository,
        scroll,
        _block(layout: layout),
        onAction: (value) => action = value,
      );
      await tester.pumpAndSettle();
      expect(repository.queries.single.brandIds, [37]);
      tester
          .widget<CatalogPaginationFooter>(find.byType(CatalogPaginationFooter))
          .onLoadMore();
      await tester.pumpAndSettle();
      expect(repository.queries.map((query) => query.page), [1, 2]);
      expect(
        repository.queries.every(
          (query) =>
              query.brandIds.single == 37 &&
              query.perPage == 2 &&
              query.sort == CatalogSort.newest,
        ),
        isTrue,
      );
      final rendered = tester.widget<ProductGridBlockWidget>(
        find.byType(ProductGridBlockWidget),
      );
      expect(rendered.block.items.map((item) => item.id), [1, 2, 3]);
      expect(rendered.block.catalogQuery, _query(37));
      final more = find.byKey(
        const ValueKey('home-products-more-branded-products'),
      );
      await tester.ensureVisible(more);
      await tester.tap(more);
      expect(action?.type, 'brand');
      expect(action?.value, '37');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    });
  }
  for (final unified in [true, false]) {
    for (final badId in <Object?>[null, 0, -1, '37', true]) {
      testWidgets(
        'invalid brand never becomes an unfiltered read: $unified/$badId',
        (tester) async {
          final repository = _Repository()
            ..fetch = (query) async => _page(query, [99]);
          final scroll = ScrollController();
          await _pump(
            tester,
            repository,
            scroll,
            _block(brand: badId, unified: unified),
          );
          await tester.pumpAndSettle();
          expect(repository.queries, isEmpty);
          if (unified) {
            expect(
              tester
                  .widget<CatalogPaginationFooter>(
                    find.byType(CatalogPaginationFooter),
                  )
                  .state
                  .loadMoreError,
              isNotNull,
            );
          } else {
            expect(find.text('Could not load more · Retry'), findsOneWidget);
          }
          await tester.pumpWidget(const SizedBox());
          scroll.dispose();
        },
      );
    }
  }
  testWidgets('mismatched query mode never sends a broadened brand request', (
    tester,
  ) async {
    final repository = _Repository()
      ..fetch = (query) async => _page(query, [99]);
    final scroll = ScrollController();
    await _pump(
      tester,
      repository,
      scroll,
      _block(
        query: {
          'kind': 'products',
          'mode': 'latest',
          'limit': 8,
          'sort': 'newest',
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(repository.queries, isEmpty);
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });
  testWidgets('switching only brand ID rejects the old in-flight response', (
    tester,
  ) async {
    final stale = Completer<CatalogPage<CatalogProduct>>();
    final repository = _Repository()
      ..fetch = (query) => query.brandIds.single == 37
          ? stale.future
          : Future.value(_page(query, [38], brand: 38));
    final scroll = ScrollController();
    await _pump(tester, repository, scroll, _block());
    expect(repository.queries.single.brandIds, [37]);
    await _pump(tester, repository, scroll, _block(brand: 38));
    await tester.pumpAndSettle();
    stale.complete(_page(repository.queries.first, [37]));
    await tester.pumpAndSettle();
    expect(repository.queries.map((query) => query.brandIds.single), [37, 38]);
    expect(
      tester
          .widget<ProductGridBlockWidget>(find.byType(ProductGridBlockWidget))
          .block
          .items
          .single
          .id,
      38,
    );
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });
  for (final responseBrand in <int?>[null, 38]) {
    testWidgets(
      'an ignored brand filter never displays unrelated products: $responseBrand',
      (tester) async {
        final repository = _Repository()
          ..fetch = (query) async => _page(query, [99], brand: responseBrand);
        final scroll = ScrollController();
        await _pump(tester, repository, scroll, _block());
        await tester.pumpAndSettle();
        expect(repository.queries.single.brandIds, [37]);
        expect(
          tester
              .widget<ProductGridBlockWidget>(
                find.byType(ProductGridBlockWidget),
              )
              .block
              .items,
          isEmpty,
        );
        expect(
          tester
              .widget<CatalogPaginationFooter>(
                find.byType(CatalogPaginationFooter),
              )
              .state
              .loadMoreError,
          isNotNull,
        );
        await tester.pumpWidget(const SizedBox());
        scroll.dispose();
      },
    );
  }
}
