// ignore_for_file: use_key_in_widget_constructors
// Frozen pre-refactor Catalog renderer. Only class/helper names changed.
// Baseline ab03f0317a9a35f8b0b7390f46f2b04e98ec297b.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_card.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/cms_page_chrome.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/preview_edit_region.dart';
class CatalogProductGridBeforeReuse extends StatelessWidget {
  const CatalogProductGridBeforeReuse({
    required this.items,
    required this.settings,
    required this.pageLayout,
  });

  final List<CatalogProduct> items;
  final CmsPageComponent settings;
  final CmsPageLayout pageLayout;

  @override
  Widget build(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width;
    final int columns = settings
        .number('columns', 2)
        .round()
        .clamp(1, 4)
        .toInt();
    final double gap = settings.number('gap', 12).clamp(0, 32).toDouble();
    final double outerHorizontalPadding = cmsContentHorizontalPadding(
      pageLayout,
      component: settings,
    );
    final double topSpacing = settings
        .number('top_spacing', (width * 0.05).clamp(18, 24))
        .clamp(0, 48)
        .toDouble();

    final double mergeUp = settings
        .number('margin_top', 0)
        .clamp(0, 80)
        .toDouble();
    final double mergeDown = settings
        .number('margin_bottom', 0)
        .clamp(0, 80)
        .toDouble();
    const EdgeInsets outerSpacing = EdgeInsets.zero;
    final EdgeInsetsGeometry innerSpacing = EdgeInsetsDirectional.fromSTEB(
      outerHorizontalPadding +
          settings.number('padding_horizontal', 0).clamp(0, 40),
      (topSpacing - mergeUp).clamp(0, topSpacing).toDouble() +
          settings.number('padding_vertical', 0).clamp(0, 40),
      outerHorizontalPadding +
          settings.number('padding_horizontal', 0).clamp(0, 40),
      (20 - mergeDown).clamp(0, 20).toDouble() +
          settings.number('padding_vertical', 0).clamp(0, 40),
    );
    return SliverPadding(
      key: const Key('catalog-product-grid-padding'),
      padding: outerSpacing,
      sliver: DecoratedSliver(
        decoration: BoxDecoration(
          color: _baselineElementColor(
            settings.string('background_color', '#FFFFFF'),
          ),
        ),
        sliver: SliverPadding(
          padding: innerSpacing,
          sliver: SliverList.builder(
            itemCount: (items.length / columns).ceil(),
            itemBuilder: (BuildContext context, int rowIndex) {
              return Padding(
                padding: EdgeInsets.only(bottom: gap),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (
                      int column = 0;
                      column < columns;
                      column++
                    ) ...<Widget>[
                      if (column > 0) SizedBox(width: gap),
                      Expanded(
                        child: rowIndex * columns + column < items.length
                            ? PreviewEditRegion(
                                page: 'catalog',
                                target: settings.id,
                                child: CatalogProductCard(
                                  key: ValueKey<int>(
                                    items[rowIndex * columns + column].id,
                                  ),
                                  product: items[rowIndex * columns + column],
                                  settings: settings,
                                  fitImageRatio: true,
                                  onTap: () => context.push(
                                    '/product/${items[rowIndex * columns + column].id}',
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

Color _baselineElementColor(String value) {
  final String hex = value.trim().replaceFirst('#', '');
  if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) return Colors.white;
  return Color(int.parse('FF$hex', radix: 16));
}
