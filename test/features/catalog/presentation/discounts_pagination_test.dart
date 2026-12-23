import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/app/app.dart';
import 'package:mobishop_store_app/app/app_router.dart';
import 'package:mobishop_store_app/app/app_startup_provider.dart';
import 'package:mobishop_store_app/core/app_design/application_identity_provider58.dart';
import 'package:mobishop_store_app/core/localization/app_locale_provider.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_filter_data.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_variation.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_category_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_grid.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The visible title can omit the ID on narrow cards.
Finder _saleCard(int id) => find.bySemanticsLabel(RegExp('Sale item $id\\b'));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('filter metadata keeps existing card data until the page changes', (
    tester,
  ) async {
    final repository = _DiscountRepository(firstCount: 20);
    await _openDiscounts(tester, repository);
    CatalogProductGrid grid() => tester.widget(find.byType(CatalogProductGrid));
    final original = grid().items;
    final first = original.first;
    repository.filterReady.complete(const CatalogFilterData());
    await tester.pumpAndSettle();
    expect(grid().items, same(original));
    expect(grid().items.first, same(first));
    expect(repository.pages, [1]);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -120));
    await tester.pump();
    repository.completeNextPage();
    await tester.pumpAndSettle();
    expect(grid().items, isNot(same(original)));
    expect(grid().items.last.id, 21);
    expect(original.length, 20);
  });

  testWidgets('Discounts starts page two on the first forward scroll', (
    tester,
  ) async {
    final repository = _DiscountRepository(firstCount: 16);
    await _openDiscounts(tester, repository);
    expect(find.byType(CatalogProductGrid), findsOneWidget);
    expect(_saleCard(1), findsOneWidget);
    expect(repository.pages, [1]);
    // Even unresolved optional filters cannot block first paint.
    expect(repository.filterReady.isCompleted, isFalse);

    final scroll = find.byType(CustomScrollView);
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
        )
        .position;
    expect(position.extentAfter, greaterThan(1040));
    final gesture = await tester.startGesture(tester.getCenter(scroll));
    await gesture.moveBy(const Offset(0, -100));
    await tester.pump();
    expect(position.extentAfter, greaterThan(1040));
    expect(repository.pages, [1, 2]);
    await gesture.up();

    await tester.fling(scroll, const Offset(0, -640), 2600);
    await tester.pump(const Duration(milliseconds: 350));
    expect(repository.pages, [1, 2]);

    repository.completeNextPage();
    await tester.pumpAndSettle();
    expect(repository.pages, [1, 2]);
    expect(find.byType(CatalogProductGrid), findsOneWidget);
    expect(repository.queries.every((query) => query.onSale == true), isTrue);
    await tester.scrollUntilVisible(_saleCard(17), 200);
    expect(_saleCard(17), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a forward swipe loads more when Discounts fits on screen',
    (tester) async {
      final repository = _DiscountRepository(firstCount: 2);
      await _openDiscounts(tester, repository);
      final scroll = find.byType(CustomScrollView);
      expect(repository.pages, [1]);

      final cardContext = tester.element(_saleCard(1));
      ScrollUpdateNotification(
        context: cardContext,
        metrics: FixedScrollMetrics(
          minScrollExtent: 0,
          maxScrollExtent: 1,
          pixels: 1,
          viewportDimension: 100,
          axisDirection: AxisDirection.right,
          devicePixelRatio: 1,
        ),
        scrollDelta: 1,
      ).dispatch(cardContext);
      await tester.pump();
      expect(repository.pages, [1]);

      await tester.drag(scroll, const Offset(0, 120));
      await tester.pumpAndSettle();
      expect(repository.pages, [1]);

      await tester.drag(scroll, const Offset(0, -120));
      await tester.pump();
      expect(repository.pages, [1, 2]);

      repository.completeNextPage();
      await tester.pumpAndSettle();
      expect(_saleCard(3), findsOneWidget);
      final grid = tester.widget<CatalogProductGrid>(
        find.byType(CatalogProductGrid),
      );
      expect(grid.items.map((item) => item.id), [1, 2, 3]);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('Discounts keeps the failure visible until explicit retry', (
    tester,
  ) async {
    final repository = _DiscountRepository(firstCount: 2);
    await _openDiscounts(tester, repository);
    final scroll = find.byType(CustomScrollView);

    await tester.drag(scroll, const Offset(0, -120));
    await tester.pump();
    expect(repository.pages, [1, 2]);
    repository.nextPage.completeError(StateError('Temporary network failure'));
    await tester.pumpAndSettle();

    final retry = find.textContaining('Could not load more products');
    expect(retry, findsOneWidget);
    await tester.drag(scroll, const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(repository.pages, [1, 2]);
    expect(retry, findsOneWidget);

    await tester.tap(retry);
    await tester.pump();
    expect(repository.pages, [1, 2, 2]);
    repository.completeNextPage();
    await tester.pumpAndSettle();
    expect(_saleCard(1), findsOneWidget);
    expect(_saleCard(3), findsOneWidget);
    expect(retry, findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final mode in ['load_more', 'numbers']) {
    testWidgets('Discounts keeps manual pagination for $mode', (tester) async {
      final repository = _DiscountRepository(firstCount: 2);
      await _openDiscounts(tester, repository, mode: mode);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -160));
      await tester.pumpAndSettle();
      expect(repository.pages, [1]);

      final pageButton = mode == 'numbers'
          ? find.widgetWithText(OutlinedButton, '2')
          : find.widgetWithText(FilledButton, 'Load more');
      await tester.tap(pageButton);
      await tester.pump();
      expect(repository.pages, [1, 2]);
      repository.completeNextPage();
      await tester.pumpAndSettle();
      expect(_saleCard(3), findsOneWidget);
      expect(_saleCard(1), mode == 'numbers' ? findsNothing : findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> _openDiscounts(
  WidgetTester tester,
  _DiscountRepository repository, {
  String mode = 'automatic',
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);
  final router = createAppRouter(initialLocation: '/discounts');
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appStartupProvider.overrideWith((ref) async {}),
        applicationIdentity58Provider.overrideWithValue(null),
        appLocaleProvider.overrideWithValue(const Locale('en')),
        catalogRepositoryProvider.overrideWithValue(repository),
        cartBadgeCountProvider.overrideWithValue(0),
        cmsPageLayoutProvider.overrideWith((ref, page) async {
          final base = CmsPageLayout.fallback(page);
          if (page != 'catalog') return base;
          return CmsPageLayout(
            page: page,
            header: base.header,
            footer: base.footer,
            elements: [
              for (final element in base.elements)
                if (element.type == 'product_grid')
                  CmsPageComponent(
                    id: element.id,
                    type: element.type,
                    enabled: true,
                    settings: {
                      ...element.settings,
                      'pagination_mode': mode,
                      'products_per_page': repository.firstCount,
                      'show_name': true,
                    },
                  )
                else
                  element,
            ],
          );
        }),
      ],
      child: MobiShopApp(router: router),
    ),
  );
  await tester.pumpAndSettle();
  expect(router.routeInformationProvider.value.uri.path, '/discounts');
}

class _DiscountRepository implements CatalogRepository {
  _DiscountRepository({required this.firstCount});

  final int firstCount;
  final filterReady = Completer<CatalogFilterData>();
  final queries = <CatalogProductQuery>[];
  late Completer<CatalogPage<CatalogProduct>> nextPage;
  Iterable<int> get pages => queries.map((query) => query.page);

  @override
  Future<CatalogPage<CatalogProduct>> getProducts(CatalogProductQuery query) {
    queries.add(query);
    if (query.page == 1) {
      return Future.value(_products(query, 1, firstCount));
    }
    nextPage = Completer<CatalogPage<CatalogProduct>>();
    return nextPage.future;
  }

  void completeNextPage() {
    // The storefront can move a discounted item between pages. Keep just
    // one visible copy of the repeated ID when rendering the next batch.
    nextPage.complete(_products(queries.last, firstCount, 2));
  }

  CatalogPage<CatalogProduct> _products(
    CatalogProductQuery query,
    int first,
    int count,
  ) => CatalogPage(
    items: [
      for (var id = first; id < first + count; id++)
        CatalogProduct(
          id: id,
          name: 'Sale item $id',
          slug: 'sale-$id',
          type: 'simple',
          isOnSale: true,
          prices: const CatalogMoney(
            currencyCode: 'USD',
            currencySymbol: r'$',
            currencyMinorUnit: 2,
            priceMinor: '1000',
          ),
        ),
    ],
    page: query.page,
    perPage: query.perPage,
    totalItems: firstCount + 1,
    totalPages: 2,
  );

  @override
  Future<CatalogFilterData> getFilterData(
    CatalogProductQuery query, {
    Iterable<String> attributeTaxonomies = const [],
  }) => filterReady.future;

  @override
  Future<CatalogPage<CatalogCategory>> getCategories(
    CatalogCategoryQuery query,
  ) => throw UnimplementedError();

  @override
  Future<CatalogProduct> getProduct(int productId) =>
      throw UnimplementedError();

  @override
  Future<List<CatalogVariation>> getVariations(int productId) =>
      throw UnimplementedError();
}
