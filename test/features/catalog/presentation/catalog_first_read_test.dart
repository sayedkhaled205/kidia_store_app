import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/core/analytics/mobile_analytics.dart';
import 'package:mobishop_store_app/features/brands/domain/entities/store_brand.dart';
import 'package:mobishop_store_app/features/brands/presentation/providers/brands_providers.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';
import 'package:mobishop_store_app/features/catalog/presentation/models/catalog_category_tree.dart';
import 'package:mobishop_store_app/features/catalog/presentation/pages/catalog_product_list_screen.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_category_providers.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_filter_sheet.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_grid.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_recommendations.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/shared/widgets/product/shared_product_card_provider.dart';

import '../../wishlist/support/wishlist_test_data.dart';

class _Analytics implements MobileAnalytics {
  _Analytics(this.calls);
  final List<String> calls;
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #trackInBackground) {
      calls.add(invocation.positionalArguments.first as String);
      return null;
    }
    return super.noSuchMethod(invocation);
  }
}

class _Reads {
  final calls = <String>[];
  final products = Completer<CatalogPage<CatalogProduct>>();
  final brands = Completer<List<StoreBrand>>();
  late final repo = FakeWishlistCatalogRepository(
    onGetProducts: (query) {
      calls.add('products');
      return products.future;
    },
  );

  Future<void> open(
    WidgetTester tester, {
    bool category = false,
    bool flat = false,
    bool childRail = false,
  }) async {
    final base = CmsPageLayout.fallback('catalog');
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: CatalogProductListView(
              showSearchField: !category,
              request: category
                  ? const CatalogProductListRequest(
                      categoryId: 42,
                      pageSize: 12,
                    )
                  : const CatalogProductListRequest(
                      search: 'kids',
                      searchOnly: true,
                    ),
              pageLayout: CmsPageLayout(
                page: 'catalog',
                header: base.header,
                footer: base.footer,
                elements: [
                  for (final e in base.elements)
                    if (e.type == 'filter_bar')
                      CmsPageComponent(
                        id: e.id,
                        type: e.type,
                        enabled: true,
                        settings: {
                          'button_style': flat ? 'flat' : 'outlined',
                          'filter_brand': true,
                        },
                      )
                    else
                      e,
                ],
              ),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mobileAnalyticsProvider.overrideWithValue(_Analytics(calls)),
          catalogRepositoryProvider.overrideWithValue(repo),
          catalogFilterBrandsProvider.overrideWith((_) {
            calls.add('brands');
            return brands.future;
          }),
          catalogCategoryTreeProvider.overrideWith((_) {
            calls.add('tree');
            return const CatalogCategoryTree(roots: [], totalCategories: 0);
          }),
          cmsPageLayoutProvider.overrideWith((_, page) {
            final base = CmsPageLayout.fallback(page);
            if (page != 'category') return base;
            return CmsPageLayout(
              page: page,
              header: base.header,
              footer: base.footer,
              elements: base.elements,
              settings: {
                'category_general': {
                  'navigation_mode': childRail
                      ? 'products_with_children'
                      : 'products',
                },
              },
            );
          }),
          sharedProductCardProvider.overrideWithValue(null),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
  }
}

void main() {
  for (final category in [false, true]) {
    testWidgets('product read first and only once, category $category', (
      tester,
    ) async {
      final reads = _Reads();
      await reads.open(tester, category: category);
      final initial = ['products', category ? 'view_category' : 'search'];
      expect(reads.calls, initial);
      final query = reads.repo.productQueries.single;
      expect(query.page, 1);
      expect(query.perPage, category ? 12 : 20);
      expect(query.search, category ? '' : 'kids');
      expect(query.categoryIds, category ? [42] : isEmpty);
      expect(query.homeCardsOnly, isFalse);
      reads.products.complete(
        catalogPage([wishlistProductOne, wishlistProductThree]),
      );
      await tester.pumpAndSettle();
      expect(reads.calls, [...initial, 'brands']);
      final grid = tester.widget<CatalogProductGrid>(
        find.byType(CatalogProductGrid),
      );
      expect(grid.items.map((i) => i.id), [1, 3]);
      expect(grid.items.first.currentPrice, contains('85'));
      expect(grid.items.first.isInStock, isTrue);
      expect(grid.items.last.isInStock, isFalse);
    });
  }

  testWidgets('enabled category rail still starts after the product request', (
    tester,
  ) async {
    final reads = _Reads();
    await reads.open(tester, category: true, childRail: true);
    expect(reads.calls, ['products', 'view_category', 'tree']);
    reads.products.complete(catalogPage([wishlistProductOne]));
    await tester.pumpAndSettle();
    expect(reads.calls, ['products', 'view_category', 'tree', 'brands']);
  });

  testWidgets(
    'leaving the page while waiting does not start deferred brand work',
    (tester) async {
      final reads = _Reads();
      await reads.open(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      reads.products.complete(catalogPage([wishlistProductOne]));
      await tester.pumpAndSettle();
      expect(reads.calls, ['products', 'search']);
    },
  );

  for (final flat in [false, true]) {
    testWidgets(
      'early filter shows incoming brands and retains input, flat $flat',
      (tester) async {
        final reads = _Reads();
        await reads.open(tester, flat: flat);
        expect(reads.calls, ['products', 'search']);
        await tester.tap(find.byKey(const Key('catalog-filter-button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(reads.calls, ['products', 'search', 'brands']);
        expect(find.byType(CatalogProductFilterSheet), findsOneWidget);
        final minimum = find.byKey(const Key('catalog-minimum-price'));
        await tester.enterText(minimum, '15');
        reads.brands.complete([
          const StoreBrand(id: 10, name: 'Cloud', slug: 'cloud'),
        ]);
        await tester.pump();
        await tester.pump();
        // A scoped search must not show every brand before results arrive.
        expect(find.byKey(const Key('catalog-brand-filter')), findsNothing);
        expect(find.text('15'), findsOneWidget);
        reads.products.complete(
          catalogPage([
            const CatalogProduct(
              id: 1,
              name: 'Cloud jacket',
              slug: 'cloud-jacket',
              type: 'simple',
              prices: wishlistMoney,
              isInStock: true,
              brands: [CatalogCategory(id: 10, name: 'Cloud', slug: 'cloud')],
            ),
          ]),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('catalog-brand-filter')), findsOneWidget);
        expect(find.text('15'), findsOneWidget);
        expect(reads.calls, ['products', 'search', 'brands']);
      },
    );
  }

  testWidgets(
    'sign-in wishlist uses one full popular page before optional card layout',
    (tester) async {
      final reads = _Reads();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedProductCardProvider.overrideWith((_) {
              reads.calls.add('style');
              return null;
            }),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: CatalogRecommendations(
                  settings: const CmsPageComponent(
                    id: 'sign_in_recommendations',
                    type: 'sign_in_recommendations',
                    enabled: true,
                    settings: {'limit': 12},
                  ),
                  repository: reads.repo,
                  horizontalPadding: 0,
                  cardBuilder: (product, _) => Text(product.name),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(reads.calls, ['products']);
      final query = reads.repo.productQueries.single;
      expect(query.sort, CatalogSort.popularity);
      expect(query.perPage, 12);
      expect(query.homeCardsOnly, isFalse);
      reads.products.complete(catalogPage([wishlistProductOne]));
      await tester.pumpAndSettle();
      expect(reads.calls, ['products', 'style']);
      expect(find.text(wishlistProductOne.name), findsOneWidget);
    },
  );
}
