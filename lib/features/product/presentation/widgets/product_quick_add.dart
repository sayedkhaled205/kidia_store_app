import 'package:mobishop_store_app/features/page_builder/presentation/widgets/preview_edit_region.dart';
import 'package:flutter/material.dart';
import 'product_option_tiles.dart';
import 'product_quantity_selector.dart';
import 'unavailable_product_option.dart';
import 'package:mobishop_store_app/core/app_design/app_ui_controls.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_wishlist_button.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_wishlist_appearance.dart';
import 'package:mobishop_store_app/app/hosted_commerce_screen297.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../product_cart_action.dart';
import '../product_presentation.dart';
import '../product_image_download.dart';
import '../product_image_gallery.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/product/application/product_detail_controller.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_image_swiper.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_quick_add_appearance.dart';

class ProductQuickAddButton extends StatelessWidget {
  const ProductQuickAddButton({
    required this.productId,
    this.enabled = true,
    this.iconVariant = 'bag',
    this.iconStyle = 'outline',
    this.iconSize = 22,
    this.iconColor,
    this.showBackground = true,
    this.backgroundColor,
    this.backgroundRadius = 24,
    this.backgroundSize = 40,
    this.appearance,
    super.key,
  });

  final int productId;
  final bool enabled;
  final String iconVariant;
  final String iconStyle;
  final double iconSize;
  final Color? iconColor;
  final bool showBackground;
  final Color? backgroundColor;
  final double backgroundRadius;
  final double backgroundSize;
  final ProductQuickAddAppearance? appearance;

  IconData get _icon {
    final String resolvedStyle = appearance?.iconStyle ?? iconStyle;
    final bool filled = resolvedStyle == 'filled';
    switch (appearance?.iconVariant ?? iconVariant) {
      case 'cart':
        return filled ? Icons.shopping_cart : Icons.shopping_cart_outlined;
      case 'basket':
        return filled ? Icons.shopping_basket : Icons.shopping_basket_outlined;
      default:
        return filled || resolvedStyle == 'rounded'
            ? Icons.shopping_bag_rounded
            : Icons.shopping_bag_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (productId <= 0 || !enabled) {
      return const SizedBox.shrink();
    }
    final double resolvedSize = (appearance?.backgroundSize ?? backgroundSize)
        .clamp(10, 64)
        .toDouble();
    return SizedBox.square(
      key: Key('quick-add-shell-$productId'),
      dimension: resolvedSize,
      child: Material(
        color: (appearance?.showBackground ?? showBackground)
            ? appearance?.backgroundColor ??
                  backgroundColor ??
                  Theme.of(context).colorScheme.surface.withValues(alpha: 0.94)
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            (appearance?.backgroundRadius ?? backgroundRadius)
                .clamp(0, 40)
                .toDouble(),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: IconButton(
          key: Key('quick-add-product-$productId'),
          tooltip: Localizations.localeOf(context).languageCode == 'ar'
              ? 'إضافة سريعة للسلة'
              : 'Quick add to cart',
          onPressed: () {
            final source = ProviderScope.containerOf(
              context,
              listen: false,
            ).read(catalogRepositoryProvider);
            if (source is CatalogProductOpenSource) {
              (source as CatalogProductOpenSource).beginProductOpen(productId);
            }
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              sheetAnimationStyle: const AnimationStyle(
                duration: Duration(milliseconds: 145),
                reverseDuration: Duration(milliseconds: 125),
              ),
              backgroundColor: Colors.transparent,
              builder: (BuildContext context) =>
                  _ProductQuickAddSheet(productId: productId),
            );
          },
          iconSize: (appearance?.iconSize ?? iconSize).clamp(10, 36).toDouble(),
          color:
              appearance?.iconColor ??
              iconColor ??
              Theme.of(context).colorScheme.onSurface,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          icon: _buildIcon(),
        ),
      ),
    );
  }

  Widget _buildIcon() {
    final double size = (appearance?.iconSize ?? iconSize)
        .clamp(10, 36)
        .toDouble();
    final String variant = appearance?.iconVariant ?? iconVariant;
    if (variant != 'bag') {
      return Icon(_icon);
    }
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Positioned.fill(child: Icon(_icon, size: size)),
          PositionedDirectional(
            end: -1,
            bottom: -1,
            child: Icon(Icons.add_rounded, size: size * 0.46),
          ),
        ],
      ),
    );
  }
}

class _ProductQuickAddSheet extends ConsumerStatefulWidget {
  const _ProductQuickAddSheet({required this.productId});

  final int productId;

  @override
  ConsumerState<_ProductQuickAddSheet> createState() =>
      _ProductQuickAddSheetState();
}

class _ProductQuickAddSheetState extends ConsumerState<_ProductQuickAddSheet> {
  late final ProductDetailController _controller;

  @override
  void initState() {
    super.initState();
    _controller = ProductDetailController(
      repository: ref.read(catalogRepositoryProvider),
      productId: widget.productId,
    )..load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Material(
      key: const Key('product-quick-add-sheet'),
      color: colors.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: AnimatedBuilder(
          animation: _controller.detailChanges,
          builder: (BuildContext context, Widget? child) {
            if (_controller.status == ProductDetailStatus.loading ||
                _controller.status == ProductDetailStatus.initial) {
              return const SizedBox(
                height: 320,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (_controller.status != ProductDetailStatus.success ||
                _controller.product == null) {
              return SizedBox(
                height: 260,
                child: Center(
                  child: Text(
                    _controller.status == ProductDetailStatus.empty
                        ? (Localizations.localeOf(context).languageCode == 'ar'
                              ? 'هذا المنتج غير متاح حالياً.'
                              : 'This product is no longer available.')
                        : _controller.loadError ?? 'تعذر تحميل المنتج.',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            return _content(context, _controller.product!);
          },
        ),
      ),
    );
  }

  Widget _content(BuildContext context, CatalogProduct product) {
    final headingColor = productHeadingColor(context);
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final layout = ref.watch(cmsPageLayoutProvider('product')).value;
    final footer = layout?.footer;
    final variations = layout?.element('variations');
    final wishlistFooter =
        footer?.string('quick_add_layout', 'button') == 'wishlist_button';
    final ui = AppUiControlsScope.of(context);
    final sidePadding = ui.numberOr('quickadd_side_padding', 20);
    final verticalPadding = ui.optionalNumber('quickadd_vertical_padding');
    final radius = ui.optionalNumber('quickadd_button_radius');
    final fontSize = ui.optionalNumber('quickadd_button_font_size');
    final displayedPrice = _controller.displayedPrice;
    final String price = displayedPrice == null
        ? ''
        : productAmount(displayedPrice, arabic);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: IconButton(
              key: const Key('product-quick-add-close'),
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (product.images.isNotEmpty)
                    SizedBox(
                      height: 190,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: product.images.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (BuildContext context, int index) =>
                            SizedBox(
                              width: 150,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: GestureDetector(
                                  key: Key('quick-add-image-$index'),
                                  onLongPress: () => downloadProductImage(
                                    context,
                                    product.images[index].source,
                                  ),
                                  onTap: () =>
                                      Navigator.of(
                                        context,
                                        rootNavigator: true,
                                      ).push<void>(
                                        MaterialPageRoute<void>(
                                          builder: (_) => ProductImageGallery(
                                            images: product.images,
                                            productName: product.name,
                                            initialIndex: index,
                                          ),
                                        ),
                                      ),
                                  child: ProductImageSwiper(
                                    imageUrls: [
                                      product.images[index].source.toString(),
                                    ],
                                    compactCoverUrl: product
                                        .images[index]
                                        .compactVariant
                                        ?.toString(),
                                    semanticLabel: product.name,
                                  ),
                                ),
                              ),
                            ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          product.name,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      Text(
                        price,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: headingColor,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 32),
                  if (usesHostedOdooCart297)
                    Text(
                      Localizations.localeOf(context).languageCode == 'ar'
                          ? 'اختار المقاس والكمية وكمّل الشراء في صفحة المنتج بالمتجر.'
                          : 'Choose options and quantity, then complete your purchase on the store product page.',
                    ),
                  for (final ProductOptionGroup group
                      in usesHostedOdooCart297
                          ? const <ProductOptionGroup>[]
                          : _controller.optionGroups) ...<Widget>[
                    Text(
                      productHeading(group.label, arabic),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: headingColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (ProductOptionTiles.shouldUse(
                      _controller,
                      group,
                      variations?.string('style', 'chips'),
                    ))
                      PreviewEditRegion(
                        page: 'product',
                        target: 'variations',
                        child: ProductOptionTiles(
                          controller: _controller,
                          group: group,
                          height:
                              variations
                                  ?.number('chip_height', 52)
                                  .clamp(30, 56) ??
                              52,
                          radius:
                              variations?.number('chip_radius', 8).clamp(0, 32) ??
                              8,
                        ),
                      )
                    else
                      PreviewEditRegion(
                        page: 'product',
                        target: 'variations',
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: group.values
                              .map((ProductOptionValue option) {
                                final bool selected =
                                    _controller.selectedAttributes[group.key] ==
                                    option.value;
                                final bool available = _controller
                                    .isOptionAvailable(group.key, option.value);
                                final chip = ChoiceChip(
                                  selected: available && selected,
                                  label: Text(option.label),
                                  onSelected: available
                                      ? (_) => _controller.selectOption(
                                          group.key,
                                          option.value,
                                        )
                                      : null,
                                );
                                return available
                                    ? chip
                                    : UnavailableProductOption(
                                        borderRadius: const BorderRadius.all(
                                          Radius.circular(8),
                                        ),
                                        verticalInset: 10,
                                        child: chip,
                                      );
                              })
                              .toList(growable: false),
                        ),
                      ),
                    const SizedBox(height: 18),
                  ],
                  if (product.hasVariations &&
                      showsAvailableQuantity(variations))
                    PreviewEditRegion(
                      page: 'product',
                      target: 'variations',
                      item: 'show_available_quantity',
                      child: ProductAvailabilityNotice(
                        controller: _controller,
                        variations: variations,
                      ),
                    ),
                  if (showsQuantityBelowOptions(variations))
                    PreviewEditRegion(
                      page: 'product',
                      target: 'variations',
                      item: 'show_quantity',
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: ProductQuantitySelector(controller: _controller),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_controller.addError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: ProductAddError(controller: _controller),
            ),
          if (wishlistFooter)
            PreviewEditRegion(
              page: 'product',
              target: 'controls:quickadd',
              child: ProductQuickAddFooter(
                productId: product.id,
                settings: footer!,
                adding: _controller.isAdding,
                added: _controller.recentlyAdded,
                onAdd: usesHostedOdooCart297
                    ? (product.isPurchasable ? _addToCart : null)
                    : (_controller.canAddToCart ? _addToCart : null),
                hosted: usesHostedOdooCart297,
              ),
            )
          else
            PreviewEditRegion(
              page: 'product',
              target: 'controls:quickadd',
              item: 'quickadd_button_height',
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  sidePadding,
                  verticalPadding ?? 12,
                  sidePadding,
                  verticalPadding ?? 16,
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: ui.numberOr('quickadd_button_height', 54),
                  child: FilledButton.icon(
                    key: const Key('product-quick-add-submit'),
                    style: radius == null && fontSize == null
                        ? null
                        : FilledButton.styleFrom(
                            shape: radius == null
                                ? null
                                : RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(radius),
                                  ),
                            textStyle: fontSize == null
                                ? null
                                : Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(fontSize: fontSize),
                          ),
                    onPressed: usesHostedOdooCart297
                        ? (_controller.product?.isPurchasable == true
                              ? _addToCart
                              : null)
                        : (_controller.canAddToCart ? _addToCart : null),
                    icon: _controller.isAdding
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            _controller.recentlyAdded
                                ? Icons.check_rounded
                                : Icons.shopping_bag_outlined,
                          ),
                    label: _AddLabel(
                      arabic: arabic,
                      added: _controller.recentlyAdded,
                      hosted: usesHostedOdooCart297,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _addToCart() async {
    if (usesHostedOdooCart297) {
      await openHostedProduct297(context, ref, _controller.product?.permalink);
      return;
    }
    final addSelection = ref.read(addProductPurchaseSelectionProvider);
    await _controller.addToCart(
      productCartAction(addSelection),
      showConfirmation: true,
    );
  }
}

class _AddLabel extends StatelessWidget {
  const _AddLabel({
    required this.arabic,
    required this.added,
    required this.hosted,
  });
  final bool arabic;
  final bool added;
  final bool hosted;

  @override
  Widget build(BuildContext context) {
    if (added) {
      return Semantics(
        liveRegion: true,
        child: Text(
          arabic ? 'تمت الإضافة للسلة' : 'Added to cart',
          key: const Key('quick-add-confirmation'),
          textAlign: TextAlign.center,
        ),
      );
    }
    return Text(
      hosted
          ? (arabic ? 'متابعة في المتجر' : 'Continue on store')
          : (arabic ? 'أضف إلى السلة' : 'Add to cart'),
      textAlign: TextAlign.center,
    );
  }
}

/// Quick add changes only its action row; the gallery and option picker stay shared.
class ProductQuickAddFooter extends StatelessWidget {
  const ProductQuickAddFooter({
    required this.productId,
    required this.settings,
    required this.onAdd,
    this.adding = false,
    this.added = false,
    this.hosted = false,
    super.key,
  });
  final int productId;
  final CmsPageComponent settings;
  final VoidCallback? onAdd;
  final bool adding;
  final bool added;
  final bool hosted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ui = AppUiControlsScope.of(context);
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    Color color(String key, Color fallback) {
      final hex = settings.string(key, '').replaceFirst('#', '');
      return hex.length == 6 && int.tryParse(hex, radix: 16) != null
          ? Color(0xff000000 | int.parse(hex, radix: 16))
          : fallback;
    }

    return DecoratedBox(
      key: const Key('quick-add-wishlist-footer'),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          top: BorderSide(color: colors.outlineVariant, width: 0.5),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: ui.numberOr('quickadd_side_padding', 16),
          vertical: ui.numberOr('quickadd_vertical_padding', 10),
        ),
        child: Row(
          children: [
            SizedBox(
              width: ui.numberOr('quickadd_wishlist_width', 68),
              child: PreviewEditRegion(
                page: 'product',
                target: 'controls:quickadd',
                item: 'quickadd_wishlist_icon_size',
                child: ProductWishlistButton(
                  productId: productId,
                  label: arabic ? 'المفضلة' : 'Wishlist',
                  appearance: ProductWishlistAppearance(
                    enabled: true,
                    showBackground: false,
                    backgroundSize: 40,
                    iconSize: ui.numberOr('quickadd_wishlist_icon_size', 26),
                    iconColor: color('like_color', colors.onSurface),
                  ),
                ),
              ),
            ),
            SizedBox(width: ui.numberOr('quickadd_gap', 12)),
            Expanded(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: ui.numberOr(
                    'quickadd_button_height',
                    settings.number('button_height', 52).clamp(48, 80),
                  ),
                ),
                child: PreviewEditRegion(
                  page: 'product',
                  target: 'controls:quickadd',
                  item: 'quickadd_button_height',
                  child: FilledButton(
                    key: const Key('product-quick-add-submit'),
                    onPressed: adding ? null : onAdd,
                    style: FilledButton.styleFrom(
                      backgroundColor: color('button_color', colors.primary),
                      foregroundColor: color(
                        'button_text_color',
                        colors.onPrimary,
                      ),
                      shape: ui.optionalNumber('quickadd_button_radius') == null
                          ? const StadiumBorder()
                          : RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                ui.optionalNumber('quickadd_button_radius')!,
                              ),
                            ),
                      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontSize: ui.optionalNumber('quickadd_button_font_size'),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                    child: adding
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : _AddLabel(arabic: arabic, added: added, hosted: hosted),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
