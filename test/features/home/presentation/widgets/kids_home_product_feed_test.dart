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
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_pagination_footer.dart';
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';

ProductGridBlock scopedBlock({String mode = 'load_more', Object limit = 7,
  String source = 'category', String layout = 'grid'}) => HomeBlockModel.fromJson({
  'id': 'scoped', 'type': 'product_grid', 'enabled': true,
  'data': {
    'limit': limit, 'layout': layout, 'source': source,
    'category_id': 37, 'product_ids': '9,8,7',
    'catalog_query': {'search': 'shoe', 'sort': 'relevance'},
    'catalog_settings': {'products_per_page': 3, 'pagination_mode': mode,
      'show_cart': false, 'show_wishlist': false}, 'items': <dynamic>[],
  },
}) as ProductGridBlock;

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

ProductGridBlock block(Object limit, {String name = 'Seed', String price = '25', String layout = 'grid', String source = 'latest', bool hasSeed = true}) =>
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
              if (hasSeed) {
                'id': 1,
                'name': name,
                'image_url': '',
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
  {ProductGridBlock? seed, bool rtl = false}
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [catalogRepositoryProvider.overrideWithValue(repository)],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            controller: scroll,
            child: Directionality(
              textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              child: KidsHomeProductFeed(
                block: seed ?? block('all'),
                scrollController: scroll,
                onAction: (_) {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  for (final layout in ['grid', 'carousel']) {
    for (final rtl in [false, true]) {
      testWidgets(
        'Home $layout ${rtl ? 'RTL' : 'LTR'} starts its next 12 earlier only after forward scrolling',
        (tester) async {
          tester.view.physicalSize = const Size(390, 700);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final second = Completer<CatalogPage<CatalogProduct>>();
          final repository = _Repository()
            ..fetch = (query) async => query.page == 2
                ? second.future
                : page(query, List.generate(12, (i) => i + 1), more: true);
          final hydrated = await hydrateSavedHome58({
            'version': 1, 'page': 'home', 'locale': 'en',
            'updated_at': '2026-12-06T00:00:00Z',
            'blocks': [{
              'id': 'early-next', 'type': 'product_grid', 'enabled': true,
              'data': {
                'limit': 'all', 'layout': layout, 'item_width': 164,
                'catalog_settings': {
                  'pagination_mode': 'none', 'products_per_page': 12,
                  'image_ratio': 0.75,
                  'show_cart': false, 'show_wishlist': false,
                }, 'items': <dynamic>[],
              },
              'catalog_query': {'kind': 'products', 'mode': 'category',
                'category_id': 37, 'limit': 12, 'sort': 'newest'},
            }],
          }, repository, locale: 'en');
          final scroll = ScrollController();
          addTearDown(scroll.dispose);
          await _pumpFeed(tester, repository, scroll,
              seed: hydrated.blocks.single as ProductGridBlock, rtl: rtl);
          await tester.pumpAndSettle();
          await tester.pump(const Duration(seconds: 2));
          // Hydration's original page is the only startup request.
          expect(repository.queries.map((q) => q.page), [1]);
          final horizontal = find.byWidgetPredicate((widget) =>
              widget is ListView && widget.scrollDirection == Axis.horizontal);
          final active = layout == 'carousel'
              ? tester.widget<ListView>(horizontal).controller!
              : scroll;
          final remaining = layout == 'carousel' ? 450.0 : 750.0;
          final oldLead = (active.position.viewportDimension * .85)
              .clamp(160.0, 520.0);
          expect(remaining, greaterThan(oldLead));
          expect(active.position.maxScrollExtent, greaterThan(remaining + 80));
          // A small forward move and then a reverse move still request nothing.
          active.jumpTo(40);
          await tester.pump();
          active.jumpTo(0);
          await tester.pump();
          expect(repository.queries.map((q) => q.page), [1]);

          active.jumpTo(active.position.maxScrollExtent - remaining);
          await tester.pump();
          expect(repository.queries.map((q) => q.page), [1, 2]);
          expect(repository.queries.every((q) => q.perPage == 12), isTrue);
          expect(repository.queries.every((q) => q.categoryIds.single == 37), isTrue);
          expect(repository.queries.every((q) => q.sort == CatalogSort.newest), isTrue);
          active.jumpTo(active.offset + 30);
          await tester.pump();
          active.jumpTo(active.offset - 20);
          await tester.pump();
          expect(repository.queries.map((q) => q.page), [1, 2]);

          second.complete(page(repository.queries.last,
              List.generate(12, (i) => i + 13), more: true));
          await tester.pumpAndSettle();
          await tester.pump(const Duration(seconds: 2));
          expect(repository.queries.map((q) => q.page), [1, 2]);
          final items = tester.widget<ProductGridBlockWidget>(
              find.byType(ProductGridBlockWidget)).block.items;
          expect(items.map((p) => p.id), List.generate(24, (i) => i + 1));
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }

  testWidgets('an empty Home feed uses quiet cards during its first read',
      (tester) async {
    final first = Completer<CatalogPage<CatalogProduct>>();
    final repository = _Repository()..fetch = (_) => first.future;
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await _pumpFeed(tester, repository, scroll, seed: scopedBlock());
    expect(repository.queries.single.homeCardsOnly, isTrue);
    expect(find.byKey(const ValueKey('home-product-loading-scoped')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.textContaining('Loading more'), findsNothing);
    first.complete(page(repository.queries.single, [31, 32]));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-product-loading-scoped')), findsNothing);
    expect(find.text('Item 31'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Catalog keeps its default continuation status', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CatalogPaginationFooter(
          state: CatalogProductListState(search: '', isLoadingMore: true),
          settings: const CmsPageComponent(id: 'grid', type: 'product_grid', enabled: true, settings: {}),
          onRetry: () {},
          onLoadMore: () {},
          onLoadPage: (_) {},
        ),
      ),
    ));
    expect(find.textContaining('Loading more'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets(
    'Home prefetches a slow next page before the old edge without a footer status',
    (tester) async {
      final second = Completer<CatalogPage<CatalogProduct>>();
      final repository = _Repository()..fetch = (query) async {
        if (query.page == 2) return second.future;
        return page(query, List.generate(12, (i) => i + 1), more: true);
      };
      final hydrated = await hydrateSavedHome58({
        'version': 1, 'page': 'home', 'locale': 'en',
        'updated_at': '2026-12-06T00:00:00Z',
        'blocks': [{
          'id': 'flash-sale', 'type': 'product_grid', 'enabled': true,
          'data': {'limit': 'all', 'catalog_settings': {
            'pagination_mode': 'none', 'products_per_page': 12,
            'show_cart': false, 'show_wishlist': false,
          }, 'items': <dynamic>[]},
          'catalog_query': {'kind': 'products', 'mode': 'on_sale',
            'limit': 20, 'sort': 'newest'},
        }],
      }, repository, locale: 'en');
      final scroll = ScrollController();
      await _pumpFeed(tester, repository, scroll, seed: hydrated.blocks.single as ProductGridBlock);
      final loadingCard = find.byKey(
        const ValueKey('home-product-next-loading-flash-sale'),
        skipOffstage: false,
      );
      expect(loadingCard, findsNothing);
      expect(repository.queries.map((q) => q.page), [1]);
      expect(scroll.position.maxScrollExtent, greaterThan(240));

      // Start a slow request before the old 120px window.
      scroll.jumpTo(scroll.position.maxScrollExtent - 240);
      await tester.pump();
      expect(repository.queries.map((q) => q.page), [1, 2]);
      expect(repository.queries.every((q) => q.onSale == true), isTrue);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.textContaining('Loading more'), findsNothing);
      expect(find.byType(CatalogPaginationFooter), findsNothing);
      List<int> ids() => tester.widget<ProductGridBlockWidget>(
        find.byType(ProductGridBlockWidget),
      ).block.items.map((p) => p.id).toList();
      expect(ids(), List.generate(12, (i) => i + 1));
      expect(loadingCard, findsOneWidget);
      expect(
        find.descendant(of: loadingCard, matching: find.byType(InkWell)),
        findsNothing,
      );
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pump();
      expect(repository.queries.map((q) => q.page), [1, 2]);

      final loadingPosition = tester.getTopLeft(loadingCard);
      second.complete(page(repository.queries.last, List.generate(12, (i) => i + 13), more: true));
      await tester.pumpAndSettle();
      expect(ids(), List.generate(24, (i) => i + 1));
      expect(tester.getTopLeft(find.byKey(const ValueKey<int>(13))), loadingPosition);
      expect(loadingCard, findsNothing);
      expect(repository.queries.map((q) => q.page), [1, 2]);

      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    },
  );


  for (final rtl in [false, true]) {
    testWidgets(
      'Home carousel fills its next card slot without moving ${rtl ? 'RTL' : 'LTR'} products',
      (tester) async {
        final second = Completer<CatalogPage<CatalogProduct>>();
        final repository = _Repository()
          ..fetch = (query) async => query.page == 2
              ? second.future
              : page(query, List.generate(12, (i) => i + 1), more: true);
        final hydrated = await hydrateSavedHome58({
          'version': 1,
          'page': 'home',
          'locale': 'en',
          'updated_at': '2026-12-06T00:00:00Z',
          'blocks': [
            {
              'id': 'rail',
              'type': 'product_grid',
              'enabled': true,
              'data': {
                'limit': 'all',
                'layout': 'carousel',
                'item_width': 164,
                'catalog_settings': {
                  'pagination_mode': 'none',
                  'products_per_page': 12,
                  'show_cart': false,
                  'show_wishlist': false,
                },
                'items': <dynamic>[],
              },
              'catalog_query': {
                'kind': 'products',
                'mode': 'on_sale',
                'limit': 12,
                'sort': 'newest',
              },
            },
          ],
        }, repository, locale: 'en');
        final scroll = ScrollController();
        addTearDown(scroll.dispose);
        await _pumpFeed(
          tester,
          repository,
          scroll,
          seed: hydrated.blocks.single as ProductGridBlock,
          rtl: rtl,
        );
        await tester.pumpAndSettle();
        final list = find.byWidgetPredicate(
          (widget) => widget is ListView && widget.scrollDirection == Axis.horizontal,
        );
        final controller = tester.widget<ListView>(list).controller!;
        final oldEnd = controller.position.maxScrollExtent;
        final oldListHeight = tester.getSize(list).height;
        final loading = find.byKey(const ValueKey('home-product-next-loading-rail'));
        expect(loading, findsNothing);

        controller.jumpTo(oldEnd);
        await tester.pumpAndSettle();
        expect(repository.queries.map((q) => q.page), [1, 2]);
        expect(controller.offset, oldEnd);
        expect(tester.getSize(list).height, oldListHeight);

        final endWithSlot = controller.position.maxScrollExtent;
        expect(endWithSlot, greaterThan(oldEnd));
        controller.jumpTo(endWithSlot);
        await tester.pumpAndSettle();
        final last = find.byKey(const ValueKey<int>(12));
        expect(loading.hitTestable(), findsNothing);
        final slot = tester.getRect(loading);
        expect(slot.width, tester.getSize(last).width);
        expect(slot.center.dx.compareTo(tester.getCenter(last).dx), rtl ? -1 : 1);
        expect(find.byType(CatalogPaginationFooter), findsNothing);

        second.complete(page(repository.queries.last, [13, 14]));
        await tester.pumpAndSettle();
        final product = find.byKey(const ValueKey<int>(13));
        expect(tester.getTopLeft(product), slot.topLeft);
        expect(controller.offset, endWithSlot);
        expect(loading, findsNothing);
        expect(repository.queries.map((q) => q.page), [1, 2]);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('Home manual CTA stays put and retry remains usable without a loading status', (tester) async {
    final second = Completer<CatalogPage<CatalogProduct>>();
    var attempts = 0;
    final repository = _Repository()..fetch = (q) async {
      if (q.page == 1) return page(q, [1, 2, 3], more: true);
      if (++attempts == 1) return second.future;
      return page(q, [4, 5]);
    };
    final scroll = ScrollController();
    await _pumpFeed(tester, repository, scroll, seed: scopedBlock());
    await tester.pumpAndSettle();

    final cta = find.widgetWithText(FilledButton, 'Load more');
    await tester.ensureVisible(cta);
    final before = tester.getRect(cta);
    await tester.tap(cta);
    await tester.pump();
    expect(tester.getRect(cta), before);
    expect(tester.widget<FilledButton>(cta).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.textContaining('Loading more'), findsNothing);
    expect(repository.queries.map((q) => q.page), [1, 2]);

    second.completeError(StateError('network'));
    await tester.pumpAndSettle();
    final retry = find.text('Could not load more products · Try again');
    expect(retry, findsOneWidget);
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(repository.queries.map((q) => q.page), [1, 2, 2]);
    expect(
      tester.widget<ProductGridBlockWidget>(find.byType(ProductGridBlockWidget))
          .block.items.map((p) => p.id),
      [1, 2, 3, 4, 5],
    );
    expect(retry, findsNothing);

    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });

  testWidgets('All plus no pagination uses the hydrated first 12 and lazily reaches every match', (tester) async {
    final repository = _Repository()..fetch = (query) async => page(
      query,
      [for (var id = (query.page - 1) * query.perPage + 1;
          id <= query.page * query.perPage && id <= 27; id++) id],
      more: query.page * query.perPage < 27,
    );
    final hydrated = await hydrateSavedHome58({
      'version': 1, 'page': 'home', 'locale': 'en', 'updated_at': '2026-12-04T00:00:00Z',
      'blocks': [{
        'id': 'all-in-category', 'type': 'product_grid', 'enabled': true,
        'data': {'limit': 'all', 'catalog_settings': {
          'products_per_page': 12, 'pagination_mode': 'none',
          'show_cart': false, 'show_wishlist': false}, 'items': <dynamic>[]},
        'catalog_query': {'kind': 'products', 'mode': 'category', 'limit': 20,
          'sort': 'newest', 'category_id': 37},
      }],
    }, repository, locale: 'en');
    final scroll = ScrollController();
    await _pumpFeed(tester, repository, scroll, seed: hydrated.blocks.single as ProductGridBlock);
    await tester.pumpAndSettle();
    List<int> ids() => tester.widget<ProductGridBlockWidget>(find.byType(ProductGridBlockWidget))
        .block.items.map((p) => p.id).toList();
    expect(repository.queries.map((q) => (q.page, q.perPage)), [(1, 12)]);
    expect(ids(), List.generate(12, (i) => i + 1));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(CatalogPaginationFooter), findsNothing);

    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(repository.queries.map((q) => q.page), [1, 2]);
    expect(ids(), List.generate(24, (i) => i + 1));
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(repository.queries.map((q) => q.page), [1, 2, 3]);
    expect(repository.queries.every((q) => q.categoryIds.single == 37), isTrue);
    expect(ids(), List.generate(27, (i) => i + 1));
    expect(find.byType(CatalogPaginationFooter), findsNothing);

    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });
  testWidgets(
    'scrolling to the last grid never paginates a different mounted grid',
    (tester) async {
      ProductGridBlock seed(int category) => HomeBlockModel.fromJson({
        'id': 'section-$category',
        'type': 'product_grid',
        'enabled': true,
        'data': {
          'limit': 'all',
          'source': 'category',
          'category_id': category,
          'catalog_settings': {
            'products_per_page': 12,
            'pagination_mode': 'none',
            'show_cart': false,
            'show_wishlist': false,
          },
          'items': [{'id': category, 'name': 'Section $category', 'price': '24', 'currency_code': 'USD', 'currency_symbol': 'USD'}],
        },
      }) as ProductGridBlock;
      final repo = _Repository()..fetch = (q) async => page(
        q,
        [q.categoryIds.single + q.page],
        more: q.page < 5,
      );
      final scroll = ScrollController();
      await tester.pumpWidget(ProviderScope(
        overrides: [catalogRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scroll,
              child: Column(
                children: [
                  KidsHomeProductFeed(block: seed(37), scrollController: scroll, onAction: (_) {}),
                  const SizedBox(height: 1200),
                  KidsHomeProductFeed(block: seed(91), scrollController: scroll, onAction: (_) {}),
                ],
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(repo.queries, isEmpty);

      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(
        repo.queries.map((q) => (q.categoryIds.single, q.page)),
        [(91, 1), (91, 2)],
      );
      // Neither an idle end position nor a reverse drag fetches more.
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(repo.queries, hasLength(2));

      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    },
  );

  testWidgets('none retains retry on failure without adding pagination buttons', (tester) async {
    final repository = _Repository()..fetch = (q) async => throw StateError('offline');
    final scroll = ScrollController();
    await _pumpFeed(tester, repository, scroll, seed: scopedBlock(mode: 'none'));
    await tester.pumpAndSettle();
    final footer = tester.widget<CatalogPaginationFooter>(find.byType(CatalogPaginationFooter));
    expect(footer.state.loadMoreError, isNotNull);
    repository.fetch = (q) async => page(q, [1,2,3]);
    footer.onRetry(); await tester.pumpAndSettle();
    expect(repository.queries.map((q) => q.page), [1,1]);
    expect(find.byType(CatalogPaginationFooter), findsNothing);
    await tester.pumpWidget(const SizedBox()); scroll.dispose();
  });
  for (final mode in ['load_more', 'numbers', 'none']) {
    testWidgets('unverified seed paints immediately in $mode; never jumps a cursor session', (tester) async {
      final repository = _Repository();
      repository.fetch = (q) async {
        // The fixture enforces the same establishment rule as a cursor backend.
        if (q.page > 1) expect(repository.queries.map((call) => call.page), [1, 2]);
        return page(q, q.page == 1 ? [1, 2, 3] : [4]);
      };
      final seed = await hydrateSavedHome58({
        'version': 1, 'page': 'home', 'locale': 'en', 'updated_at': '2026-12-04T00:00:00Z',
        'blocks': [{
          'id': 'seed', 'type': 'product_grid', 'enabled': true,
          'data': {'limit': 7, 'catalog_settings': {
            'products_per_page': 3, 'pagination_mode': mode,
            'show_cart': false, 'show_wishlist': false}, 'items': <dynamic>[]},
          'catalog_query': {'kind': 'products', 'mode': 'category', 'limit': 20, 'sort': 'newest', 'category_id': 37},
        }],
      }, _Repository()..fetch = (q) async => page(q, [1, 2], more: true), locale: 'en');
      final scroll = ScrollController();
      await _pumpFeed(tester, repository, scroll, seed: seed.blocks.single as ProductGridBlock);
      await tester.pumpAndSettle();
      expect(repository.queries, isEmpty);
      List<int> ids() => tester.widget<ProductGridBlockWidget>(find.byType(ProductGridBlockWidget))
          .block.items.map((p) => p.id).toList();
      expect(ids(), [1, 2]);
      if (mode == 'none') {
        await tester.drag(find.byType(ProductGridBlockWidget), const Offset(0, -80));
        await tester.pumpAndSettle();
        expect(repository.queries, isEmpty);
        expect(find.byType(CatalogPaginationFooter), findsNothing);
      } else {
        final footer = tester.widget<CatalogPaginationFooter>(find.byType(CatalogPaginationFooter));
        // The unknown seed must not cause a page 2 cursor read before page 1.
        if (mode == 'numbers') {
          footer.onLoadPage(2);
        } else {
          footer.onLoadMore();
        }
        await tester.pumpAndSettle();
        expect(repository.queries.map((q) => q.page), [1]);
        expect(ids(), [1, 2, 3]);
      }
      await tester.pumpWidget(const SizedBox()); scroll.dispose();
    });
  }
  testWidgets('known numbered totals are capped by section limit', (tester) async {
    final repository = _Repository()..fetch = (q) async => CatalogPage(
      items: page(q, [1,2,3]).items, page: q.page, perPage: q.perPage,
      totalItems: 99, totalPages: 33);
    final scroll = ScrollController();
    await _pumpFeed(tester, repository, scroll, seed: scopedBlock(mode: 'numbers'));
    await tester.pumpAndSettle();
    final footer = tester.widget<CatalogPaginationFooter>(find.byType(CatalogPaginationFooter));
    expect(footer.state.totalPages, 3);
    expect(footer.state.cursorPagination, isFalse);
    footer.onLoadPage(4); await tester.pumpAndSettle();
    expect(repository.queries.length, 1);
    await tester.pumpWidget(const SizedBox()); scroll.dispose();
  });
  testWidgets('section page size stays separate from total limit and retains filters', (tester) async {
    final repository = _Repository()..fetch = (q) async => page(q,
      List.generate(3, (i) => (q.page - 1) * 3 + i + 1), more: true);
    final scroll = ScrollController();
    await _pumpFeed(tester, repository, scroll, seed: scopedBlock());
    await tester.pumpAndSettle();
    expect(repository.queries.length, 1);
    CatalogPaginationFooter footer() => tester.widget(find.byType(CatalogPaginationFooter));
    footer().onLoadMore(); await tester.pumpAndSettle();
    footer().onLoadMore(); await tester.pumpAndSettle();
    expect(repository.queries.map((q) => q.page), [1,2,3]);
    expect(repository.queries.every((q) => q.perPage == 3 && q.categoryIds.single == 37), isTrue);
    expect(tester.widget<ProductGridBlockWidget>(find.byType(ProductGridBlockWidget))
      .block.items.map((p) => p.id), [1,2,3,4,5,6,7]);
    expect(footer().state.hasNextPage, isFalse);
    footer().onLoadMore(); await tester.pumpAndSettle();
    expect(repository.queries.length, 3);
    await tester.pumpWidget(const SizedBox()); scroll.dispose();
  });
  testWidgets('numbered section replaces pages and can return using cursor pagination', (tester) async {
    final repository = _Repository()..fetch = (q) async => page(q,
      List.generate(3, (i) => (q.page - 1) * 3 + i + 1), more: q.page < 3);
    final scroll = ScrollController();
    await _pumpFeed(tester, repository, scroll, seed: scopedBlock(mode: 'numbers', source: 'category'));
    await tester.pumpAndSettle();
    CatalogPaginationFooter footer() => tester.widget(find.byType(CatalogPaginationFooter));
    footer().onLoadPage(2); await tester.pumpAndSettle();
    expect(footer().state.hasPreviousPage, isTrue);
    expect(tester.widget<ProductGridBlockWidget>(find.byType(ProductGridBlockWidget))
      .block.items.map((p) => p.id), [4,5,6]);
    footer().onLoadPage(1); await tester.pumpAndSettle();
    expect(tester.widget<ProductGridBlockWidget>(find.byType(ProductGridBlockWidget))
      .block.items.map((p) => p.id), [1,2,3]);
    expect(repository.queries.every((q) => q.categoryIds.single == 37 && q.sort == CatalogSort.relevance), isTrue);
    expect(repository.queries.map((q) => q.page), [1,2,1]);
    await tester.pumpWidget(const SizedBox()); scroll.dispose();
  });
  testWidgets('finite none stays a single search page', (tester) async {
    final repository = _Repository()..fetch = (q) async => page(q, [1, 2, 3], more: true);
    final scroll = ScrollController();
    await _pumpFeed(tester, repository, scroll, seed: scopedBlock(mode: 'none', source: 'search'));
    await tester.pumpAndSettle();
    expect(find.byType(CatalogPaginationFooter), findsNothing);
    expect(repository.queries.single.search, 'shoe');
    await tester.drag(find.byType(ProductGridBlockWidget), const Offset(0, -90));
    await tester.pumpAndSettle();
    expect(repository.queries.length, 1);
    await tester.pumpWidget(const SizedBox()); scroll.dispose();
  });
  test('normalized hydration preserves complete per-section map and total cap', () async {
    const settings = {'columns': 3, 'products_per_page': 6, 'pagination_mode': 'numbers',
      'wishlist_position': 'bottom_right', 'name_font_size': 19, 'space_down': 4};
    final repository = _Repository()..fetch = (q) async => page(q, [1]);
    final result = await hydrateSavedHome58({
      'version': 1, 'page': 'home', 'locale': 'en', 'updated_at': '2026-12-04T00:00:00Z',
      'blocks': [{
        'id': 'scoped', 'type': 'product_grid', 'enabled': true,
        'data': {'limit': 25, 'catalog_settings': settings, 'items': <dynamic>[]},
        'catalog_query': {'kind': 'products', 'mode': 'search', 'limit': 6, 'sort': 'relevance', 'search': 'shoe'},
      }],
    }, repository, locale: 'en');
    final grid = result.blocks.single as ProductGridBlock;
    expect(grid.catalogSettings, settings);
    expect(grid.productLimit, 25);
    expect(grid.catalogQuery['search'], 'shoe');
    expect(grid.source, 'search');
    expect(repository.queries.single.perPage, 6);
  });
  testWidgets('underfilled RTL horizontal All lazily paginates on forward drag only', (tester) async {
    final repository = _Repository()..fetch = (q) async => page(q,
      q.page == 1 ? List.generate(20, (i) => i + 1) : [20, 21], more: q.page == 1);
    final scroll = ScrollController();
    await _pumpFeed(tester, repository, scroll, seed: block('all', layout: 'carousel'), rtl: true);
    await tester.pumpAndSettle();
    expect(repository.queries, isEmpty);
    final list = find.byType(ListView);
    final row = tester.widget<ListView>(list);
    expect(row.scrollDirection, Axis.horizontal);
    expect(row.controller!.position.maxScrollExtent, 0);
    expect(tester.widget<ProductCarouselBlockWidget>(find.byType(ProductCarouselBlockWidget)).block.itemWidth, 164.5);
    await tester.drag(list, const Offset(0, -80));
    await tester.drag(list, const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(repository.queries, isEmpty);
    await tester.drag(list, const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(repository.queries.map((q) => q.page), [1, 2]);
    final loaded = tester.widget<ProductGridBlockWidget>(find.byType(ProductGridBlockWidget)).block;
    expect(loaded.items.map((p) => p.id).toSet().length, 21);
    expect(loaded.layout, 'carousel');
    await tester.pumpWidget(const SizedBox()); scroll.dispose();
  });

  testWidgets('changing layout during a request retains data and moves paging listener', (tester) async {
    final response=Completer<CatalogPage<CatalogProduct>>();
    final repository=_Repository()..fetch=(q)=>response.future;
    final scroll=ScrollController();
    await _pumpFeed(tester,repository,scroll,seed:block('all',layout:'carousel', hasSeed: false));
    await tester.pump();
    expect(repository.queries.length,1);
    await _pumpFeed(tester,repository,scroll,seed:block('all', hasSeed: false));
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
    await _pumpFeed(tester,repository,scroll,seed:block('all',layout:'carousel', hasSeed: false));
    await tester.pump();
    await _pumpFeed(tester,repository,scroll,seed:block('all',layout:'carousel',source:'on_sale', hasSeed: false));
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
    await tester.drag(find.byType(ProductGridBlockWidget), const Offset(0, -100));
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
    await tester.drag(find.byType(ProductGridBlockWidget), const Offset(0, -80));
    await tester.drag(find.byType(ProductGridBlockWidget), const Offset(0, -80));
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
    expect(repository.queries, isEmpty);
    await tester.drag(find.byType(ProductGridBlockWidget), const Offset(0, -80));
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
