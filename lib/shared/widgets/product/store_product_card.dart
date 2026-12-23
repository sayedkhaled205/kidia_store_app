import 'package:flutter/material.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_name_direction.dart';
import 'store_product_card_data.dart';
import 'package:mobishop_store_app/features/catalog/presentation/catalog_copy.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/product/presentation/widgets/product_quick_add.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_image_swiper.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_wishlist_appearance.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_wishlist_button.dart';

class StoreProductCard extends StatelessWidget {
  const StoreProductCard({
    required this.product,
    required this.onTap,
    this.settings,
    this.fitImageRatio = false,
    this.singleLineName = false,
    this.wishlistAction,
    super.key,
  });

  final StoreProductCardData product;
  final VoidCallback? onTap;
  final CmsPageComponent? settings;
  final bool fitImageRatio;
  final bool singleLineName;
  final Widget? wishlistAction;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final CatalogCopy copy = CatalogCopy.of(context);
    final String? imageUrl = product.images.isEmpty
        ? null
        : product.images.first;
    final String currentPrice = product.currentPrice;
    final String regularPrice = product.regularPrice;
    final String cardStyle =
        settings?.string('card_style', 'outlined') ?? 'outlined';
    final double outlineWidth =
        settings?.number('card_outline_width', 1).clamp(0, 6).toDouble() ?? 1;
    final double cardRadius = settings == null
        ? 14
        : settings!.number('card_radius', 14).clamp(0, 40).toDouble();
    final double imageRatio = settings == null
        ? 1
        : settings!.number('image_ratio', 1).clamp(0.6, 1.8).toDouble();
    final double imageInset =
        settings?.number('image_inset', 5).clamp(0, 24).toDouble() ?? 5;
    final double imageRadius =
        settings?.number('image_radius', 10).clamp(0, 40).toDouble() ?? 10;
    final double contentHorizontalPadding =
        settings
            ?.number('content_horizontal_padding', 9)
            .clamp(0, 24)
            .toDouble() ??
        9;
    final double contentTopPadding =
        settings?.number('content_top_padding', 5).clamp(0, 24).toDouble() ?? 5;
    final double contentBottomPadding =
        settings?.number('content_bottom_padding', 9).clamp(0, 24).toDouble() ??
        9;
    final String pricePrefix = settings?.string('price_prefix', '') ?? '';
    final Color priceColor =
        _quickAddColor(settings?.string('price_color', '#1F2933')) ??
        colors.primary;
    final double priceSize =
        settings?.number('price_size', 14).clamp(10, 28).toDouble() ?? 14;
    // Older layouts keep the card's existing surface until a color is saved.
    final Color? priceAreaBackground = _priceAreaBackgroundColor(
      settings?.string('price_area_background_color', ''),
    );
    final bool showName = settings?.boolean('show_name', true) ?? true;
    final nameStyle = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w700,
      height: 1.25,
    );
    final bool showPrice = settings?.boolean('show_price', true) ?? true;
    final bool showRegularPrice =
        settings?.boolean('show_regular_price', true) ?? true;
    final bool showRating = settings?.boolean('show_rating', true) ?? true;
    final bool showBadge = settings?.boolean('show_badge', true) ?? true;
    final bool imageSwipeEnabled =
        settings?.boolean('enable_image_swipe', false) ?? false;
    final List<String> imageUrls = product.images;

    final Widget imageRegion = ColoredBox(
      color: colors.surface,
      child: AspectRatio(
        aspectRatio: imageRatio,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (imageUrls.isEmpty && (imageUrl == null || imageUrl.isEmpty))
              const Padding(
                padding: EdgeInsets.all(5),
                child: AppNetworkImageError(),
              )
            else
              Padding(
                padding: EdgeInsets.all(imageInset),
                child: SizedBox.expand(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(imageRadius),
                    child: ProductImageSwiper(
                      compactCoverUrl: product.compactCoverUrl,
                      imageUrls: imageUrls.isEmpty
                          ? <String>[imageUrl ?? '']
                          : imageUrls,
                      enabled: imageSwipeEnabled,
                      fit: BoxFit.cover,
                      alignment: Alignment.center,
                      semanticLabel: product.imageAlt.isNotEmpty
                          ? product.imageAlt
                          : product.name,
                    ),
                  ),
                ),
              ),
            if (!product.isInStock)
              ColoredBox(color: colors.surface.withValues(alpha: 0.68)),
            if (showBadge)
              PositionedDirectional(
                start: 8,
                top: 8,
                child: _ProductBadge(
                  label: !product.isInStock
                      ? copy.outOfStock
                      : product.isOnSale
                      ? copy.sale
                      : '',
                  isError: !product.isInStock,
                ),
              ),
            if (wishlistAction != null)
              _positionedProductAction(
                settings?.string('product_wishlist_position', 'top_end') ??
                    'top_end',
                wishlistAction!,
              ),
            if (wishlistAction == null &&
                (settings?.boolean('show_wishlist', false) ?? false))
              _positionedProductAction(
                settings?.string('product_wishlist_position', 'top_end') ??
                    'top_end',
                ProductWishlistButton(
                  productId: product.id,
                  appearance: ProductWishlistAppearance(
                    enabled: true,
                    iconVariant:
                        settings?.string(
                          'product_wishlist_icon_variant',
                          'heart',
                        ) ??
                        'heart',
                    iconStyle:
                        settings?.string(
                          'product_wishlist_icon_style',
                          'outline',
                        ) ??
                        'outline',
                    iconSize:
                        settings
                            ?.number('product_wishlist_icon_size', 20)
                            .clamp(10, 36)
                            .toDouble() ??
                        20,
                    iconColor: _quickAddColor(
                      settings?.string(
                        'product_wishlist_icon_color',
                        '#1F2933',
                      ),
                    ),
                    showBackground:
                        settings?.boolean(
                          'product_wishlist_show_background',
                          true,
                        ) ??
                        true,
                    backgroundColor: _quickAddColor(
                      settings?.string(
                        'product_wishlist_background_color',
                        '#FFFFFF',
                      ),
                    ),
                    backgroundSize:
                        settings
                            ?.number('product_wishlist_background_size', 40)
                            .clamp(20, 64)
                            .toDouble() ??
                        40,
                    backgroundRadius:
                        settings
                            ?.number('product_wishlist_radius', 24)
                            .clamp(0, 40)
                            .toDouble() ??
                        24,
                    position:
                        settings?.string(
                          'product_wishlist_position',
                          'top_end',
                        ) ??
                        'top_end',
                  ),
                ),
              ),
            if (product.isInStock &&
                (settings?.boolean('quick_add_enabled', true) ?? true))
              _positionedProductAction(
                settings?.string('quick_add_position', 'bottom_end') ??
                    'bottom_end',
                ProductQuickAddButton(
                  productId: product.id,
                  iconVariant:
                      settings?.string('quick_add_icon_variant', 'bag') ??
                      'bag',
                  iconStyle:
                      settings?.string('quick_add_icon_style', 'outline') ??
                      'outline',
                  iconSize: settings == null
                      ? 22
                      : settings!
                            .number('quick_add_icon_size', 22)
                            .clamp(10, 36)
                            .toDouble(),
                  iconColor: _quickAddColor(
                    settings?.string('quick_add_icon_color', '#1F2933'),
                  ),
                  showBackground:
                      settings?.boolean('quick_add_show_background', true) ??
                      true,
                  backgroundColor: _quickAddColor(
                    settings?.string('quick_add_background_color', '#FFFFFF'),
                  ),
                  backgroundRadius: settings == null
                      ? 24
                      : settings!
                            .number('quick_add_radius', 24)
                            .clamp(0, 40)
                            .toDouble(),
                  backgroundSize: settings == null
                      ? 40
                      : settings!
                            .number('quick_add_background_size', 40)
                            .clamp(10, 64)
                            .toDouble(),
                ),
              ),
          ],
        ),
      ),
    );

    return Semantics(
      button: onTap != null,
      label: '${product.name}, $currentPrice',
      child: Material(
        color:
            _quickAddColor(settings?.string('card_background_color', '')) ??
            colors.surfaceContainerLowest,
        elevation: cardStyle == 'elevated' ? 3 : 0,
        shadowColor: cardStyle == 'elevated'
            ? colors.shadow
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: cardStyle == 'outlined' && outlineWidth > 0
              ? BorderSide(
                  color:
                      _quickAddColor(
                        settings?.string('card_outline_color', ''),
                      ) ??
                      colors.primary,
                  width: outlineWidth,
                )
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisSize: fitImageRatio ? MainAxisSize.min : MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (fitImageRatio) imageRegion else Expanded(child: imageRegion),
              Ink(
                color: priceAreaBackground,
                width: double.infinity,
                padding: EdgeInsetsDirectional.fromSTEB(
                  contentHorizontalPadding,
                  contentTopPadding,
                  contentHorizontalPadding,
                  contentBottomPadding,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (showName) ...[
                      if (singleLineName)
                        _SingleLineName(product.name, nameStyle)
                      else
                        Text(
                          product.name,
                          textDirection: productNameDirection(
                            product.name,
                            Directionality.of(context),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: nameStyle,
                        ),
                      const SizedBox(height: 5),
                    ],
                    if (showRating && product.averageRating > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.star_rounded,
                              size: 16,
                              color: colors.tertiary,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              product.averageRating.toStringAsFixed(1),
                              style: theme.textTheme.labelSmall,
                            ),
                            if (product.reviewCount > 0)
                              Text(
                                ' (${product.reviewCount})',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    if (showPrice)
                      Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.end,
                        children: <Widget>[
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              maxLines: 1,
                              softWrap: false,
                              currentPrice.isEmpty
                                  ? '—'
                                  : '$pricePrefix$currentPrice',
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: priceColor,
                                fontWeight: FontWeight.w800,
                                fontSize: priceSize,
                              ),
                            ),
                          ),
                          if (showRegularPrice &&
                              product.isDiscounted &&
                              regularPrice.isNotEmpty)
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                regularPrice,
                                maxLines: 1,
                                softWrap: false,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SingleLineName extends StatelessWidget {
  const _SingleLineName(this.name, this.style);

  final String name;
  final TextStyle? style;

  static final _whitespace = RegExp(r'\s+');

  String _visibleName(
    BuildContext context,
    double width,
    TextDirection direction,
  ) {
    final title = name.trim().replaceAll(_whitespace, ' ');
    final firstSpace = title.indexOf(' ');
    if (firstSpace < 0 || !width.isFinite) return title;

    final textStyle = DefaultTextStyle.of(context).style
        .merge(style)
        .copyWith(
          letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
          wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
        );
    final painter = TextPainter(
      text: TextSpan(text: title, style: textStyle),
      textDirection: direction,
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    )..layout(maxWidth: width);
    final end = painter.getLineBoundary(const TextPosition(offset: 0)).end;
    painter.dispose();

    if (end == title.length) return title;
    // A line can break inside a long word or a hyphenated product code.
    final boundary = end <= firstSpace
        ? firstSpace
        : title.lastIndexOf(' ', end);
    return title.substring(0, boundary);
  }

  @override
  Widget build(BuildContext context) {
    final direction = productNameDirection(name, Directionality.of(context));
    // The card's semantics already announce the complete name and price.
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, constraints) => FittedBox(
          // Even a first word wider than the card must stay intact.
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            _visibleName(context, constraints.maxWidth, direction),
            textDirection: direction,
            style: style,
            maxLines: 1,
            softWrap: false,
          ),
        ),
      ),
    );
  }
}

Widget _positionedProductAction(String position, Widget child) {
  final bool top = position.startsWith('top_');
  final bool start = position.endsWith('_start');
  return PositionedDirectional(
    top: top ? 8 : null,
    bottom: top ? null : 8,
    start: start ? 8 : null,
    end: start ? null : 8,
    child: child,
  );
}

Color? _priceAreaBackgroundColor(String? value) {
  final match = RegExp(
    r'^#([a-fA-F0-9]{3}|[a-fA-F0-9]{6})$',
  ).firstMatch(value ?? '');
  if (match == null) return null;
  var hex = match[1]!;
  if (hex.length == 3) {
    hex = hex.split('').map((digit) => '$digit$digit').join();
  }
  return _quickAddColor(hex);
}

Color? _quickAddColor(String? value) {
  final String hex = (value ?? '').replaceFirst('#', '');
  final int? parsed = int.tryParse(hex, radix: 16);
  return parsed == null || hex.length != 6 ? null : Color(0xFF000000 | parsed);
}

class _ProductBadge extends StatelessWidget {
  const _ProductBadge({required this.label, required this.isError});

  final String label;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    if (label.isEmpty) {
      return const SizedBox.shrink();
    }

    final ColorScheme colors = Theme.of(context).colorScheme;
    final Color background = isError
        ? colors.errorContainer
        : colors.primaryContainer;
    final Color foreground = isError
        ? colors.onErrorContainer
        : colors.onPrimaryContainer;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
