import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_grid.dart';
import 'package:mobishop_store_app/features/home/data/models/home_block_model.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_frame.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card_data.dart';

import '../../../../support/catalog_grid_pixels.dart';

const _gridSettings = <String, dynamic>{
  'columns': 2,
  'gap': 8,
  'outer_horizontal_padding': 5,
  'padding_horizontal': 0,
  'top_spacing': 0,
  'card_radius': 12,
  'card_style': 'outlined',
  'card_outline_width': 0.75,
  'card_outline_color': '#4ea999',
  'image_ratio': '1:1',
  'show_wishlist': false,
  'show_cart': false,
  'show_rating': false,
};

ProductGridBlock _homeBlock() =>
    HomeBlockModel.fromJson({
          'id': 'kids293_new_arrival',
          'type': 'product_grid',
          'enabled': true,
          'data': {
            'catalog_settings': _gridSettings,
            'presentation': {'margin_horizontal': 0, 'padding_horizontal': 0},
            'items': [
              for (var id = 1; id <= 4; id++)
                {
                  'id': id,
                  'name': 'Product $id',
                  'price': '280',
                  'currency_code': 'EGP',
                  'currency_symbol': 'EGP',
                  'image_url': '',
                  'action': {'type': 'product', 'value': '$id'},
                },
            ],
          },
        })
        as ProductGridBlock;

Widget _shell(Widget child, CmsPageLayout layout, TextDirection direction) =>
    ProviderScope(
      overrides: [
        cmsPageLayoutProvider('catalog').overrideWith((ref) async => layout),
      ],
      child: MaterialApp(
        home: Directionality(
          textDirection: direction,
          child: Scaffold(
            body: RepaintBoundary(
              key: const Key('page-context-pixels'),
              child: SizedBox.expand(child: child),
            ),
          ),
        ),
      ),
    );

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    for (final direction in TextDirection.values) {
      for (final pagePadding in [0.0, 12.0]) {
        testWidgets(
          'Home uses actual Catalog page padding $pagePadding at $width $direction',
          (tester) async {
            tester.view.physicalSize = Size(width, 1100);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            // The published Catalog page uses zero padding; the missing-context
            // fallback is 20. Also check a nonzero edit to reject hardcoded zero.
            final layout = CmsPageLayout.fromJson({
              'page': 'catalog',
              'settings': {'content_horizontal_padding': pagePadding},
            });
            final block = _homeBlock();
            await tester.pumpWidget(
              _shell(
                CustomScrollView(
                  slivers: [
                    CatalogProductGrid(
                      items: block.items
                          .map(StoreProductCardData.home)
                          .toList(),
                      settings: const CmsPageComponent(
                        id: 'product_grid',
                        type: 'product_grid',
                        enabled: true,
                        settings: _gridSettings,
                      ),
                      pageLayout: layout,
                      onTap: (_) => null,
                    ),
                  ],
                ),
                layout,
                direction,
              ),
            );
            await tester.pumpAndSettle();
            final expected = [
              for (var id = 1; id <= 4; id++)
                tester.getRect(find.byKey(ValueKey<int>(id))),
            ];
            final expectedPixels = await catalogGridPixels(
              tester,
              find.byKey(const Key('page-context-pixels')),
              'catalog-context-$pagePadding-$width-${direction.name}',
            );
            await tester.pumpWidget(
              _shell(
                SingleChildScrollView(
                  child: HomeBlockFrame(
                    block: block,
                    child: ProductGridBlockWidget(
                      block: block,
                      onAction: (_) {},
                    ),
                  ),
                ),
                layout,
                direction,
              ),
            );
            await tester.pumpAndSettle();
            for (var id = 1; id <= 4; id++) {
              expect(
                tester.getRect(find.byKey(ValueKey<int>(id))),
                expected[id - 1],
                reason: 'Home must consume the actual Catalog page context.',
              );
            }
            expectSameCatalogPixels(
              expectedPixels,
              await catalogGridPixels(
                tester,
                find.byKey(const Key('page-context-pixels')),
                'home-context-$pagePadding-$width-${direction.name}',
              ),
            );
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }
}
