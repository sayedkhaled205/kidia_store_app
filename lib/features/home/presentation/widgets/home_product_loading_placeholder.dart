import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/core/app_design/app_design_providers58.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/cms_page_chrome.dart';

/// Quiet card shapes for initial Home hydration and for the next product slot.
class HomeProductLoadingPlaceholder extends ConsumerWidget {
  const HomeProductLoadingPlaceholder({required this.block, super.key})
    : _nextCard = false;

  const HomeProductLoadingPlaceholder.nextCard({required this.block, super.key})
    : _nextCard = true;

  final HomeBlock block;
  final bool _nextCard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final grid = block is ProductGridBlock ? block as ProductGridBlock : null;
    final carousel = grid == null ? block as ProductCarouselBlock : null;
    final saved = grid?.catalogSettings;
    final settings = saved == null
        ? null
        : CmsPageComponent(
            id: block.id,
            type: 'product_grid',
            enabled: true,
            settings: saved,
          );
    double number(String key, double fallback, double min, double max) =>
        (settings?.number(key, fallback) ?? fallback)
            .clamp(min, max)
            .toDouble();

    final horizontal = carousel != null || grid?.layout == 'carousel';
    final columns = number(
      'columns',
      settings == null ? grid?.columns.toDouble() ?? 2 : 2,
      1,
      4,
    ).round();
    final itemWidth = carousel?.itemWidth ?? grid!.itemWidth;
    final gap = number('gap', 12, 0, 32);
    final ratio = number(
      'image_ratio',
      settings == null ? grid?.imageRatio ?? carousel!.imageRatio : 1,
      .6,
      1.8,
    );
    final radius = number(
      'card_radius',
      settings == null ? grid?.cardRadius ?? carousel!.cardRadius : 14,
      0,
      40,
    );
    final top = number('content_top_padding', 5, 0, 24);
    final bottom = number(
      'content_bottom_padding',
      settings == null
          ? grid?.contentBottomPadding ?? carousel!.contentBottomPadding
          : 9,
      0,
      32,
    );
    final priceSize = number('price_size', 14, 10, 28);
    final showName =
        settings?.boolean('show_name', true) ??
        grid?.showName ??
        carousel!.showName;
    final showPrice =
        settings?.boolean('show_price', true) ??
        grid?.showPrice ??
        carousel!.showPrice;

    final colors = Theme.of(context).colorScheme;
    final blockColor = colors.onSurface.withValues(alpha: .08);
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final textScaler = MediaQuery.textScalerOf(context);
    Widget card() => DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: ratio,
              child: ColoredBox(
                color: blockColor,
                child: _nextCard
                    ? Center(
                        child: Icon(
                          Icons.more_horiz,
                          size: 24,
                          color: colors.onSurfaceVariant,
                        ),
                      )
                    : null,
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                number('content_horizontal_padding', 9, 0, 24),
                top,
                number('content_horizontal_padding', 9, 0, 24),
                bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showName) _bar(blockColor, .7, textScaler.scale(14)),
                  if (showName && showPrice) const SizedBox(height: 5),
                  if (showPrice)
                    _bar(blockColor, .4, textScaler.scale(priceSize)),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (_nextCard) {
      return Semantics(
        key: ValueKey('home-product-next-loading-${block.id}'),
        label: arabic
            ? 'جارٍ تحميل المزيد من المنتجات'
            : 'Loading more products',
        liveRegion: true,
        excludeSemantics: true,
        child: IgnorePointer(
          child: LayoutBuilder(
            builder: (context, constraints) => constraints.hasBoundedHeight
                ? ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      minHeight: 0,
                      maxHeight: double.infinity,
                      child: card(),
                    ),
                  )
                : card(),
          ),
        ),
      );
    }

    double inset = 16;
    double topSpacing = 8;
    if (settings != null) {
      final catalogLayout =
          ref.watch(portableAppDesign58Provider)?.pageLayout('catalog') ??
          CmsPageLayout.fallback('catalog');
      inset =
          cmsContentHorizontalPadding(catalogLayout, component: settings) +
          number('padding_horizontal', 0, 0, 40);
      final defaultTop = (MediaQuery.sizeOf(context).width * .05)
          .clamp(18, 24)
          .toDouble();
      topSpacing =
          math.max(
            0.0,
            number('top_spacing', defaultTop, 0, 48) -
                number('margin_top', 0, 0, 80),
          ) +
          number('padding_vertical', 0, 0, 40) +
          number('space_up', 0, 0, 80);
    }

    final title = grid?.title ?? carousel?.title;
    final cards = Semantics(
      key: ValueKey('home-product-loading-${block.id}'),
      label: arabic ? 'جارٍ تحميل المنتجات' : 'Loading products',
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.fromLTRB(inset, topSpacing, inset, 8),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final available = constraints.maxWidth;
            if (available <= 0) return const SizedBox.shrink();
            final spacing = math.min(gap, available / (columns * 2));
            final width = horizontal
                ? itemWidth
                : (available - spacing * (columns - 1)) / columns;
            final slots = horizontal
                ? ((available + spacing) / (width + spacing))
                      .ceil()
                      .clamp(1, 8)
                      .toInt()
                : columns;
            final count = math.min(slots, grid?.productLimit ?? slots);
            final row = Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var index = 0; index < count; index++) ...[
                  if (index > 0) SizedBox(width: spacing),
                  SizedBox(
                    key: ValueKey(
                      'home-product-loading-card-${block.id}-$index',
                    ),
                    width: width,
                    child: card(),
                  ),
                ],
              ],
            );
            if (!horizontal) return row;
            final rowWidth = count * width + math.max(0, count - 1) * spacing;
            return ClipRect(
              child: OverflowBox(
                alignment: AlignmentDirectional.centerStart,
                fit: OverflowBoxFit.deferToChild,
                minWidth: rowWidth,
                maxWidth: rowWidth,
                child: row,
              ),
            );
          },
        ),
      ),
    );
    if (title == null || title.trim().isEmpty) return cards;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeBlockTitle(
          title: title,
          showAction: false,
          actionLabel: '',
          onPressed: null,
        ),
        cards,
      ],
    );
  }

  static Widget _bar(Color color, double width, double lineHeight) => SizedBox(
    height: lineHeight,
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: FractionallySizedBox(
        widthFactor: width,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
          child: SizedBox(height: math.min(8, lineHeight)),
        ),
      ),
    ),
  );
}
