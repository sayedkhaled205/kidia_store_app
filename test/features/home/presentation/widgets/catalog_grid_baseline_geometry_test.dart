import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_grid.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/shared/widgets/product/shared_product_card_provider.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card_data.dart';
import '../../../../support/catalog_product_grid_before_reuse.dart';
import '../../../../support/catalog_grid_pixels.dart';

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    for (final direction in TextDirection.values) {
      testWidgets(
        'existing Catalog zero-space geometry preserved $width $direction',
        (tester) async {
          tester.view.physicalSize = Size(width, 1400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final products = [
            for (var i = 1; i <= 6; i++)
              CatalogProduct(
                id: i,
                name: 'Product $i with wrapped name',
                slug: 'item-$i',
                type: 'simple',
                isInStock: true,
                prices: const CatalogMoney(
                  currencyCode: 'USD',
                  currencySymbol: r'$',
                  currencyMinorUnit: 2,
                  priceMinor: '2500',
                ),
              ),
          ];
          const settings = CmsPageComponent(
            id: 'catalog',
            type: 'product_grid',
            enabled: true,
            settings: {
              'columns': 3,
              'gap': 12,
              'outer_horizontal_padding': 16,
              'top_spacing': 20,
              'margin_top': 3,
              'margin_bottom': 7,
              'padding_horizontal': 8,
              'padding_vertical': 7,
              'space_up': 0,
              'space_down': 0,
              'image_ratio': 0.8,
              'price_size': 18,
              'quick_add_enabled': false,
            },
          );
          final layout = CmsPageLayout.fallback('catalog');
          Widget app(Widget sliver) => ProviderScope(
            overrides: [sharedProductCardProvider.overrideWithValue(null)],
            child: MaterialApp(
              home: Directionality(
                textDirection: direction,
                child: Scaffold(
                  body: RepaintBoundary(
                    key: const Key('catalog-pixel-surface'),
                    child: CustomScrollView(slivers: [sliver]),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpWidget(
            app(
              CatalogProductGridBeforeReuse(
                items: products,
                settings: settings,
                pageLayout: layout,
              ),
            ),
          );
          await tester.pumpAndSettle();
          final baselinePixels = await catalogGridPixels(
            tester,
            find.byKey(const Key('catalog-pixel-surface')),
            'original-$width-${direction.name}',
          );
          final before = [
            for (var id = 1; id <= 6; id++)
              tester.getRect(find.byKey(ValueKey<int>(id))),
          ];
          await tester.pumpWidget(
            app(
              CatalogProductGrid(
                items: products.map(StoreProductCardData.catalog).toList(),
                settings: settings,
                pageLayout: layout,
                onTap: (_) => null,
              ),
            ),
          );
          await tester.pumpAndSettle();
          final sharedPixels = await catalogGridPixels(
            tester,
            find.byKey(const Key('catalog-pixel-surface')),
            'shared-$width-${direction.name}',
          );
          expectSameCatalogPixels(baselinePixels, sharedPixels);
          for (var id = 1; id <= 6; id++) {
            expect(
              tester.getRect(find.byKey(ValueKey<int>(id))),
              before[id - 1],
            );
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
