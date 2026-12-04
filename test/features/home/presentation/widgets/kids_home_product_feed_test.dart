import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_design_hydration58.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/home/data/models/home_block_model.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/kids_home_product_feed.dart';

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

ProductGridBlock block(Object limit, {String name = 'Seed', String price = '25', String layout = 'grid', String source = 'latest'}) =>
    HomeBlockModel.fromJson({
          'id': 'any-customer-final-section',
          'type': 'product_grid',
          'enabled': true,
          'data': {
            'limit': limit,
            'source': source,
            'layout': layout,
            'item_width': 164.5,
            'columns': 2,
            'quick_add_enabled': false,
            'show_wishlist': false,
            'items': [
              {
                'id': 1,
                'name': name,
                'image_url': 'https://example.com/product.png',
                'price': price,
                'currency_code': 'USD',
                'currency_symbol': r'$',
              },
            ],
          },
        })
        as ProductGridBlock;

CatalogPage<CatalogProduct> page(
  CatalogProductQuery query,
  List<int> ids, {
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
            currencyCode: 'USD',
            currencySymbol: r'$',
            currencyMinorUnit: 2,
            priceMinor: '2500',
          ),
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

Future<void> _pumpFeed(
  WidgetTester tester,
  _Repository repository,
  ScrollController scroll,
  {ProductGridBlock? seed}
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [catalogRepositoryProvider.overrideWithValue(repository)],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            controller: scroll,
            child: KidsHomeProductFeed(
              block: seed ?? block('all'),
              scrollController: scroll,
              onAction: (_) {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('horizontal All paginates its row, ignores outer scroll, and retains geometry', (tester) async {
    final repository = _Repository()..fetch = (query) async => page(query,
      query.page == 1 ? List.generate(20, (i) => i + 1) : [20, 21], more: query.page == 1);
    final scroll = ScrollController();
    await _pumpFeed(tester, repository, scroll, seed: block('all', layout:'carousel'));
    await tester.pumpAndSettle();
    expect(repository.queries.map((q)=>q.page), [1]);
    final row = tester.widget<ListView>(find.byType(ListView));
    expect(row.scrollDirection, Axis.horizontal);
    expect(tester.widget<ProductCarouselBlockWidget>(find.byType(ProductCarouselBlockWidget)).block.itemWidth,164.5);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(repository.queries.length,1);
    row.controller!.jumpTo(row.controller!.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(repository.queries.map((q)=>q.page),[1,2]);
    final loaded=tester.widget<ProductGridBlockWidget>(find.byType(ProductGridBlockWidget)).block;
    expect(loaded.items.map((p)=>p.id).toSet().length,21);
    expect(loaded.layout,'carousel');
    await tester.pumpWidget(const SizedBox());scroll.dispose();
  });

  testWidgets('changing layout during a request retains data and moves paging listener', (tester) async {
    final response=Completer<CatalogPage<CatalogProduct>>();
    final repository=_Repository()..fetch=(q)=>response.future;
    final scroll=ScrollController();
    await _pumpFeed(tester,repository,scroll,seed:block('all',layout:'carousel'));
    await tester.pump();
    expect(repository.queries.length,1);
    await _pumpFeed(tester,repository,scroll,seed:block('all'));
    response.complete(page(repository.queries.first,[1,2]));
    await tester.pumpAndSettle();
    expect(find.byType(ProductCarouselBlockWidget),findsNothing);
    expect(find.byType(GridView),findsOneWidget);
    expect(repository.queries.length,1);
    await tester.pumpWidget(const SizedBox());scroll.dispose();
  });

  testWidgets('source change ignores a stale horizontal response', (tester) async {
    final first=Completer<CatalogPage<CatalogProduct>>();
    final repository=_Repository()..fetch=(q)=> q.onSale==true ? Future.value(page(q,[55])) : first.future;
    final scroll=ScrollController();
    await _pumpFeed(tester,repository,scroll,seed:block('all',layout:'carousel'));
    await tester.pump();
    await _pumpFeed(tester,repository,scroll,seed:block('all',layout:'carousel',source:'on_sale'));
    await tester.pumpAndSettle();
    first.complete(page(repository.queries.first,[99]));
    await tester.pumpAndSettle();
    expect(tester.widget<ProductGridBlockWidget>(find.byType(ProductGridBlockWidget)).block.items.single.id,55);
    await tester.pumpWidget(const SizedBox());scroll.dispose();
  });

  testWidgets('refresh updates existing product details and preserves appended pages', (tester) async {
    final repository = _Repository()
      ..fetch = (query) async => page(query, query.page == 1 ? [1, 2] : [3], more: query.page == 1);
    final scroll = ScrollController();
    await _pumpFeed(tester, repository, scroll);
    await tester.pumpAndSettle();
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(repository.queries.map((query) => query.page), [1, 2]);
    await _pumpFeed(tester, repository, scroll, seed: block('all', name: 'Updated product', price: '45'));
    await tester.pump(const Duration(milliseconds: 100));
    final items = tester.widget<ProductGridBlockWidget>(find.byType(ProductGridBlockWidget)).block.items;
    expect(items.map((item) => item.id), [1, 2, 3]);
    expect(items.first.name, 'Updated product');
    expect(items.first.price, '45');
    expect(repository.queries.length, 2);
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });

  test('normalized All feed retains its validated catalog selection', () async {
    for (final mode in ['latest', 'category', 'on_sale', 'featured']) {
      final repository = _Repository()
        ..fetch = (query) async => page(query, []);
      final layout = await hydrateSavedHome58(
        {
          'version': 1,
          'page': 'home',
          'locale': 'en',
          'updated_at': '2026-10-24T00:00:00Z',
          'blocks': [
            {
              'id': 'any-customer-final-section',
              'type': 'product_grid',
              'enabled': true,
              'data': {'limit': 'all', 'layout':'carousel', 'item_width':164.5, 'items': <dynamic>[]},
              'catalog_query': {
                'kind': 'products',
                'mode': mode,
                'limit': 12,
                'sort': 'newest',
                if (mode == 'category') 'category_id': 37,
              },
            },
          ],
        },
        repository,
        locale: 'en',
      );
      final grid = layout.blocks.single as ProductGridBlock;
      expect(grid.loadAll, isTrue);
      expect(grid.layout,'carousel');
      expect(grid.itemWidth,164.5);
      expect(grid.source, mode);
      expect(grid.categoryId, mode == 'category' ? 37 : 0);
      expect(
        repository.queries.single.categoryIds,
        mode == 'category' ? [37] : isEmpty,
      );
    }
  });

  test('All survives parsing; numeric limits remain finite', () {
    expect(block('all').loadAll, isTrue);
    expect(block(12).loadAll, isFalse);
  });

  testWidgets('one in-flight request, deduplication and cursor exhaustion', (
    tester,
  ) async {
    final repository = _Repository();
    final first = Completer<CatalogPage<CatalogProduct>>();
    repository.fetch = (query) async =>
        query.page == 1 ? first.future : page(query, [2, 3]);
    final scroll = ScrollController();
    await _pumpFeed(tester, repository, scroll);
    await tester.pump();
    expect(repository.queries.length, 1);
    first.complete(page(repository.queries.first, [1, 2], more: true));
    await tester.pumpAndSettle();
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final grid = tester.widget<ProductGridBlockWidget>(
      find.byType(ProductGridBlockWidget),
    );
    expect(grid.block.items.map((p) => p.id), [1, 2, 3]);
    expect(repository.queries.map((q) => q.page), [1, 2]);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(repository.queries.length, 2);
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });

  testWidgets('failure keeps loaded items and retries the same page', (
    tester,
  ) async {
    final repository = _Repository();
    repository.fetch = (_) async => throw StateError('offline');
    final scroll = ScrollController();
    await _pumpFeed(tester, repository, scroll);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester
          .widget<ProductGridBlockWidget>(find.byType(ProductGridBlockWidget))
          .block
          .items
          .single
          .name,
      'Seed',
    );
    expect(repository.queries.length, 1);
    repository.fetch = (query) async => page(query, [5]);
    await tester.tap(find.text('Could not load more · Retry'));
    await tester.pumpAndSettle();
    expect(repository.queries.map((q) => q.page), [1, 1]);
    expect(
      tester
          .widget<ProductGridBlockWidget>(find.byType(ProductGridBlockWidget))
          .block
          .items
          .single
          .id,
      5,
    );
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });
}
