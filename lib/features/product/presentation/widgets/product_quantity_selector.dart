import 'package:flutter/material.dart';
import 'package:mobishop_store_app/app/hosted_commerce_screen297.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/product/application/product_detail_controller.dart';

bool showsQuantityBelowOptions(CmsPageComponent? variations) {
  return !usesHostedOdooCart297 &&
      variations != null &&
      variations.enabled &&
      variations.boolean('show_quantity', false);
}

bool showsAvailableQuantity(CmsPageComponent? variations) =>
    !usesHostedOdooCart297 &&
    (variations?.boolean('show_available_quantity', true) ?? true);

/// The store's known purchase limit for the selected options.
class ProductAvailabilityNotice extends StatelessWidget {
  const ProductAvailabilityNotice({
    required this.controller,
    required this.variations,
    super.key,
  });

  final ProductDetailController controller;
  final CmsPageComponent? variations;

  Color _noticeColor(ThemeData theme) {
    final hex = variations?.string('available_quantity_color', '').trim() ?? '';
    if (!RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch(hex)) {
      return theme.colorScheme.error;
    }
    return Color(0xFF000000 | int.parse(hex.replaceFirst('#', ''), radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final int? available = controller.selectedVariationAvailableQuantity;
    if (available == null) return const SizedBox.shrink();

    final bool arabic = Localizations.localeOf(context).languageCode == 'ar';
    final ThemeData theme = Theme.of(context);
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Semantics(
          liveRegion: true,
          child: Text(
            arabic
                ? 'المتاح للطلب: $available'
                : 'Available to order: $available',
            key: const Key('selected-variation-available-quantity'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: _noticeColor(theme),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class ProductQuantitySelector extends StatelessWidget {
  const ProductQuantitySelector({required this.controller, super.key});

  final ProductDetailController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => _buildControls(context),
  );

  Widget _buildControls(BuildContext context) {
    final arabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';
    final ThemeData theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            arabic ? 'الكمية' : 'Quantity',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 8),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: SizedBox(
            height: 42,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                IconButton(
                  key: const Key('quantity-decrement'),
                  tooltip: arabic ? 'تقليل الكمية' : 'Decrease quantity',
                  onPressed: controller.canDecreaseQuantity
                      ? controller.decrementQuantity
                      : null,
                  iconSize: 20,
                  padding: const EdgeInsets.all(8),
                  constraints: const BoxConstraints.tightFor(
                    width: 40,
                    height: 40,
                  ),
                  icon: const Icon(Icons.remove_rounded),
                ),
                SizedBox(
                  width: 30,
                  child: Text(
                    '${controller.quantity}',
                    key: const Key('product-quantity'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
                IconButton(
                  key: const Key('quantity-increment'),
                  tooltip: arabic ? 'زيادة الكمية' : 'Increase quantity',
                  onPressed: controller.canIncreaseQuantity
                      ? controller.incrementQuantity
                      : null,
                  iconSize: 20,
                  padding: const EdgeInsets.all(8),
                  constraints: const BoxConstraints.tightFor(
                    width: 40,
                    height: 40,
                  ),
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
