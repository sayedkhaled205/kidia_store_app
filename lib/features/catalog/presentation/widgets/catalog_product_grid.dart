import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/cms_page_chrome.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card_data.dart';

/// The Catalog Product Grid renderer; Home supplies only its data and actions.
class CatalogProductGrid extends StatelessWidget {
  const CatalogProductGrid({
    required this.items,
    required this.settings,
    required this.onTap,
    this.cardSettings,
    this.pageLayout,
    this.decorateCard,
    this.sliver = true,
    this.horizontal = false,
    this.itemWidth = 168,
    this.scrollController,
    super.key,
  });
  final List<StoreProductCardData> items;
  final CmsPageComponent settings;
  final CmsPageComponent? cardSettings;
  final CmsPageLayout? pageLayout;
  final VoidCallback? Function(int index) onTap;
  final Widget Function(Widget card, int index)? decorateCard;
  final bool sliver, horizontal;
  final double itemWidth;
  final ScrollController? scrollController;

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
      pageLayout ?? CmsPageLayout.fallback('catalog'),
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
          settings.number('padding_vertical', 0).clamp(0, 40) +
          settings.number('space_up', 0).clamp(0, 80),
      outerHorizontalPadding +
          settings.number('padding_horizontal', 0).clamp(0, 40),
      (20 - mergeDown).clamp(0, 20).toDouble() +
          settings.number('padding_vertical', 0).clamp(0, 40) +
          settings.number('space_down', 0).clamp(0, 80),
    );
    Widget card(int index) {
      final child = StoreProductCard(
        key: ValueKey<int>(items[index].id),
        product: items[index],
        settings: cardSettings ?? settings,
        fitImageRatio: true,
        onTap: onTap(index),
      );
      return decorateCard?.call(child, index) ?? child;
    }

    Widget row(BuildContext context, int rowIndex) => Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int column = 0; column < columns; column++) ...[
            if (column > 0) SizedBox(width: gap),
            Expanded(
              child: rowIndex * columns + column < items.length
                  ? card(rowIndex * columns + column)
                  : const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    );
    final decoration = BoxDecoration(
      color: _elementColor(settings.string('background_color', '#FFFFFF')),
    );
    if (sliver) {
      return SliverPadding(
        key: const Key('catalog-product-grid-padding'),
        padding: outerSpacing,
        sliver: DecoratedSliver(
          decoration: decoration,
          sliver: SliverPadding(
            padding: innerSpacing,
            sliver: SliverList.builder(
              itemCount: (items.length / columns).ceil(),
              itemBuilder: row,
            ),
          ),
        ),
      );
    }
    return DecoratedBox(
      decoration: decoration,
      child: Padding(
        padding: innerSpacing,
        child: horizontal
            ? _HorizontalCatalogProducts(
                controller: scrollController,
                count: items.length,
                itemWidth: itemWidth,
                gap: gap,
                initialHeight:
                    itemWidth /
                    (cardSettings ?? settings)
                        .number('image_ratio', 1)
                        .clamp(0.6, 1.8),
                itemBuilder: card,
              )
            : ListView.builder(
                padding: EdgeInsets.zero,
                primary: false,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: (items.length / columns).ceil(),
                itemBuilder: row,
              ),
      ),
    );
  }
}

/// A horizontal viewport must have a finite cross-axis extent. Measure only
/// the lazily mounted Catalog cards at their natural height; never build all
/// products or reproduce their typography in a height estimator.
class _HorizontalCatalogProducts extends StatefulWidget {
  const _HorizontalCatalogProducts({
    required this.count,
    required this.itemWidth,
    required this.gap,
    required this.initialHeight,
    required this.itemBuilder,
    this.controller,
  });
  final int count;
  final double itemWidth, gap, initialHeight;
  final Widget Function(int) itemBuilder;
  final ScrollController? controller;
  @override
  State<_HorizontalCatalogProducts> createState() =>
      _HorizontalCatalogProductsState();
}

class _HorizontalCatalogProductsState
    extends State<_HorizontalCatalogProducts> {
  final _heights = <Object, double>{};
  final _pending = <Object, double?>{};
  bool _scheduled = false;
  double? _height;

  void _measure(Object token, double? height) {
    _pending[token] = height;
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      for (final entry in _pending.entries) {
        if (entry.value == null) {
          _heights.remove(entry.key);
        } else {
          _heights[entry.key] = entry.value!;
        }
      }
      _pending.clear();
      final next = _heights.values.fold<double>(0, (a, b) => a > b ? a : b);
      if (next > 0 && next != _height) setState(() => _height = next);
    });
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: widget.count == 0 ? 0 : _height ?? widget.initialHeight,
    child: ListView.separated(
      controller: widget.controller,
      primary: false,
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.zero,
      addAutomaticKeepAlives: false,
      itemCount: widget.count,
      separatorBuilder: (_, index) => SizedBox(width: widget.gap),
      itemBuilder: (_, index) => SizedBox(
        width: widget.itemWidth,
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: 0,
          maxHeight: double.infinity,
          child: _MeasureCatalogCard(
            onSize: _measure,
            child: widget.itemBuilder(index),
          ),
        ),
      ),
    ),
  );
}

class _MeasureCatalogCard extends SingleChildRenderObjectWidget {
  const _MeasureCatalogCard({required this.onSize, required super.child});
  final void Function(Object, double?) onSize;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _CatalogCardSize(onSize);
  @override
  void updateRenderObject(BuildContext context, _CatalogCardSize renderObject) {
    renderObject.onSize = onSize;
  }
}

class _CatalogCardSize extends RenderProxyBox {
  _CatalogCardSize(this.onSize);
  void Function(Object, double?) onSize;
  Size? _reported;
  @override
  void performLayout() {
    super.performLayout();
    if (size != _reported) {
      _reported = size;
      onSize(this, size.height);
    }
  }

  @override
  void detach() {
    onSize(this, null);
    _reported = null;
    super.detach();
  }
}

Color _elementColor(String value) {
  final hex = value.trim().replaceFirst('#', '');
  if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) return Colors.white;
  return Color(int.parse('FF$hex', radix: 16));
}
