import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_card.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/product/presentation/product_detail_screen.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card.dart';

import '../support/product_test_data.dart';

void main() {
  for (final show in [true, false]) {
    testWidgets(
      'related product switches apply over shared appearance ($show)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(600, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const related = CatalogProduct(
          id: 62,
          name: 'Related sale item',
          slug: 'related-sale-item',
          type: 'simple',
          prices: testMoney,
          isOnSale: true,
          isInStock: true,
          averageRating: 4.2,
          reviewCount: 12,
        );
        final repository = ProductFakeCatalogRepository()
          ..relatedProducts = [related];
        final productLayout = CmsPageLayout.fromJson({
          'page': 'product',
          'elements': [
            {
              'id': 'related_products',
              'settings': {
                'show_name': show,
                'show_price': true,
                'show_regular_price': show,
                'show_rating': show,
                'show_badge': show,
                'show_wishlist': show,
                'enable_image_swipe': show,
                'quick_add_show_background': show,
                'product_wishlist_show_background': show,
                'show_quick_add': show,
                'quick_add_enabled': true,
              },
            },
          ],
        });
        final catalogLayout = CmsPageLayout.fromJson({
          'page': 'catalog',
          'elements': [
            {
              'id': 'product_grid',
              'settings': {
                'share_style_across_app': true,
                'card_radius': 18,
                'show_name': !show,
                'show_price': false,
                'show_regular_price': !show,
                'show_rating': !show,
                'show_badge': !show,
                'show_wishlist': !show,
                'enable_image_swipe': !show,
                'quick_add_show_background': !show,
                'product_wishlist_show_background': !show,
                'quick_add_enabled': !show,
              },
            },
          ],
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              cmsPageLayoutProvider.overrideWith(
                (ref, page) async => page == 'product'
                    ? productLayout
                    : page == 'catalog'
                    ? catalogLayout
                    : CmsPageLayout.fallback(page),
              ),
            ],
            child: MaterialApp(
              home: ProductDetailScreen(
                productId: simpleProduct.id,
                repository: repository,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final card = find.byType(CatalogProductCard);
        expect(card, findsOneWidget);
        final storeCard = tester.widget<StoreProductCard>(
          find.descendant(of: card, matching: find.byType(StoreProductCard)),
        );
        final visibility = show ? findsOneWidget : findsNothing;
        expect(storeCard.settings!.number('card_radius', 0), 18);
        expect(storeCard.settings!.boolean('enable_image_swipe', !show), show);
        expect(
          storeCard.settings!.boolean('quick_add_show_background', !show),
          show,
        );
        expect(
          storeCard.settings!.boolean(
            'product_wishlist_show_background',
            !show,
          ),
          show,
        );
        for (final text in [
          related.name,
          storeCard.product.regularPrice,
          '4.2',
          'Sale',
        ]) {
          expect(
            find.descendant(of: card, matching: find.text(text)),
            visibility,
          );
        }
        expect(
          find.descendant(
            of: card,
            matching: find.text(storeCard.product.currentPrice),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('quick-add-product-62')), visibility);
        expect(find.byKey(const Key('product-card-wishlist-62')), visibility);
      },
    );
  }
}
