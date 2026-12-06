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
    this.trailingItem,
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

  /// Presentation-only slot. It never participates in product actions.
  final Widget? trailingItem;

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
    final itemCount = items.length + (trailingItem == null ? 0 : 1);
    Widget card(int index) {
      if (index == items.length) return trailingItem!;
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
              child: rowIndex * columns + column < itemCount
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
              itemCount: (itemCount / columns).ceil(),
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
                settings: settings,
                count: itemCount,
                trailingIndex: trailingItem == null ? null : items.length,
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
                itemCount: (itemCount / columns).ceil(),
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
    required this.settings,
    required this.count,
    required this.itemWidth,
    required this.gap,
    required this.initialHeight,
    required this.itemBuilder,
    this.controller,
    this.trailingIndex,
  });
  final CmsPageComponent settings;
  final int count;
  final int? trailingIndex;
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

  ScrollController? _ownedController;
  ScrollController get _controller =>
      widget.controller ?? (_ownedController ??= ScrollController());
  bool _overflow = false, _atStart = true, _atEnd = true;
  bool _refreshScheduled = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_refreshNavigation);
    _scheduleNavigation();
  }

  @override
  void didUpdateWidget(covariant _HorizontalCatalogProducts oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _ownedController)?.removeListener(
        _refreshNavigation,
      );
      _controller.addListener(_refreshNavigation);
    }
    _scheduleNavigation();
  }

  void _scheduleNavigation() {
    if (_refreshScheduled) return;
    _refreshScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshScheduled = false;
      if (mounted) _refreshNavigation();
    });
  }

  void _refreshNavigation() {
    if (!mounted ||
        !_controller.hasClients ||
        _controller.positions.length != 1) {
      return;
    }
    final position = _controller.position;
    final overflow = position.maxScrollExtent > 1;
    final start = position.pixels <= position.minScrollExtent + 1;
    final end = position.pixels >= position.maxScrollExtent - 1;
    if (overflow != _overflow || start != _atStart || end != _atEnd) {
      setState(() {
        _overflow = overflow;
        _atStart = start;
        _atEnd = end;
      });
    }
  }

  void _move(int direction) {
    if (!_controller.hasClients || _controller.positions.length != 1) return;
    final position = _controller.position;
    final target =
        (position.pixels + direction * (widget.itemWidth + widget.gap))
            .clamp(position.minScrollExtent, position.maxScrollExtent)
            .toDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpTo(target);
    } else {
      _controller.animateTo(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  Widget _arrow(int direction) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final style = widget.settings.string('arrow_style', 'circle');
    return IconButton(
      key: ValueKey('product-carousel-${direction < 0 ? 'previous' : 'next'}'),
      tooltip: direction < 0
          ? (rtl ? 'السابق' : 'Previous')
          : (rtl ? 'التالي' : 'Next'),
      onPressed: (direction < 0 ? _atStart : _atEnd)
          ? null
          : () => _move(direction),
      iconSize: widget.settings
          .number('arrow_size', 22)
          .clamp(16, 36)
          .toDouble(),
      color: _elementColor(widget.settings.string('arrow_color', '#1F2933')),
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        backgroundColor: style == 'plain'
            ? Colors.transparent
            : _elementColor(
                widget.settings.string('arrow_background', '#FFFFFF'),
              ),
        shape: style == 'rounded'
            ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))
            : const CircleBorder(),
      ),
      icon: Icon(direction < 0 ? Icons.chevron_left : Icons.chevron_right),
    );
  }

  @override
  void dispose() {
    (widget.controller ?? _ownedController)?.removeListener(_refreshNavigation);
    _ownedController?.dispose();
    super.dispose();
  }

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
  Widget build(BuildContext context) {
    _scheduleNavigation();
    final viewport = SizedBox(
      height: widget.count == 0 ? 0 : _height ?? widget.initialHeight,
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (_) {
          _scheduleNavigation();
          return false;
        },
        child: ListView.separated(
          controller: _controller,
          primary: false,
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.zero,
          addAutomaticKeepAlives: false,
          itemCount: widget.count,
          separatorBuilder: (_, index) => SizedBox(width: widget.gap),
          itemBuilder: (_, index) => SizedBox(
            width: widget.itemWidth,
            child: index == widget.trailingIndex
                ? widget.itemBuilder(index)
                : OverflowBox(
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
      ),
    );
    if (!widget.settings.boolean('show_arrows', false) || !_overflow) {
      return viewport;
    }
    final position = widget.settings.string('arrow_position', 'sides');
    if (position == 'top' || position == 'bottom') {
      final arrows = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [_arrow(-1), _arrow(1)],
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (position == 'top') arrows,
          viewport,
          if (position == 'bottom') arrows,
        ],
      );
    }
    return Stack(
      children: [
        viewport,
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          child: Center(child: _arrow(-1)),
        ),
        PositionedDirectional(
          end: 0,
          top: 0,
          bottom: 0,
          child: Center(child: _arrow(1)),
        ),
      ],
    );
  }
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
  var hex = value.trim().replaceFirst('#', '');
  if (RegExp(r'^[0-9a-fA-F]{3}$').hasMatch(hex)) {
    hex = hex.split('').map((digit) => '$digit$digit').join();
  }
  if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) return Colors.white;
  return Color(int.parse('FF$hex', radix: 16));
}
