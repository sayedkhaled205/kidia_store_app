import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_card.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/wishlist/presentation/wishlist_screen.dart';

import '../support/wishlist_test_data.dart';

void main() {
  testWidgets(
    'Wishlist count above 12 loads on request and stops at that count',
    (tester) async {
      final repository = FakeWishlistCatalogRepository(
        onGetProducts: (query) async =>
            _page(query, firstId: (query.page - 1) * 12 + 1, count: 12),
      );

      await _showWishlist(tester, repository, 14);

      expect(repository.productQueries.map((query) => query.page), [1]);
      expect(
        _visibleProductIds(tester),
        List.generate(12, (index) => index + 1),
      );
      await tester.tap(_loadMore);
      await tester.pumpAndSettle();

      expect(repository.productQueries.map((query) => query.page), [1, 2]);
      expect(repository.productQueries.map((query) => query.perPage), [12, 12]);
      expect(
        repository.productQueries.map((query) => query.sort),
        everyElement(CatalogSort.popularity),
      );
      expect(
        _visibleProductIds(tester),
        List.generate(14, (index) => index + 1),
      );
      expect(_loadMore, findsNothing);
    },
  );

  testWidgets(
    'All keeps previous results on retry and stops at the last page',
    (tester) async {
      bool fail = true;
      final repository = FakeWishlistCatalogRepository(
        onGetProducts: (query) async {
          if (query.page == 2 && fail) {
            fail = false;
            throw StateError('Temporary network failure');
          }
          return switch (query.page) {
            1 => _page(query, firstId: 1, count: 12),
            2 => _page(query, firstId: 12, count: 12),
            _ => _page(query, firstId: 24, count: 2),
          };
        },
      );
      await _showWishlist(tester, repository, 'all');

      expect(repository.productQueries.map((query) => query.page), [1]);
      await tester.tap(_loadMore);
      await tester.pumpAndSettle();
      expect(_visibleProductIds(tester).length, 12);
      expect(find.textContaining('Try again'), findsOneWidget);

      await tester.tap(_loadMore);
      await tester.pumpAndSettle();
      expect(
        _visibleProductIds(tester),
        List.generate(23, (index) => index + 1),
      );

      await tester.tap(_loadMore);
      await tester.pumpAndSettle();
      expect(
        _visibleProductIds(tester),
        List.generate(25, (index) => index + 1),
      );
      expect(repository.productQueries.map((query) => query.page), [
        1,
        2,
        2,
        3,
      ]);
      expect(repository.productQueries.map((query) => query.perPage), [
        12,
        12,
        12,
        12,
      ]);
      expect(_loadMore, findsNothing);
    },
  );
}

final Finder _loadMore = find.byKey(
  const Key('wishlist-recommendations-load-more'),
);

Iterable<int> _visibleProductIds(WidgetTester tester) => tester
    .widgetList<CatalogProductCard>(find.byType(CatalogProductCard))
    .map((card) => card.product.id);

Future<void> _showWishlist(
  WidgetTester tester,
  FakeWishlistCatalogRepository catalog,
  Object limit,
) async {
  await tester.binding.setSurfaceSize(const Size(420, 6000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final base = CmsPageLayout.fallback('wishlist');
  final layout = CmsPageLayout(
    page: base.page,
    header: base.header,
    footer: base.footer,
    elements: [
      for (final element in base.elements)
        if (element.type == 'empty_recommendations')
          CmsPageComponent(
            id: element.id,
            type: element.type,
            enabled: true,
            settings: {
              ...element.settings,
              'limit': limit,
              'quick_add_enabled': false,
            },
          ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        cmsPageLayoutProvider('wishlist').overrideWith((_) async => layout),
      ],
      child: MaterialApp(
        home: WishlistScreen(
          repository: FakeWishlistRepository(),
          catalogRepository: catalog,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

CatalogPage<CatalogProduct> _page(
  CatalogProductQuery query, {
  required int firstId,
  required int count,
}) {
  return CatalogPage(
    items: List.generate(count, (index) {
      final id = firstId + index;
      return CatalogProduct(
        id: id,
        name: 'Product $id',
        slug: 'product-$id',
        type: 'simple',
        prices: wishlistMoney,
      );
    }),
    page: query.page,
    perPage: query.perPage,
    totalItems: 26,
    totalPages: 3,
  );
}
