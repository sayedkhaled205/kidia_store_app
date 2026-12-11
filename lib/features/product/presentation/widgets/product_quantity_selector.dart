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

class ProductQuantitySelector extends StatelessWidget {
  const ProductQuantitySelector({required this.controller, super.key});

  final ProductDetailController controller;

  @override
  Widget build(BuildContext context) {
    final arabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            arabic ? 'الكمية' : 'Quantity',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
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
