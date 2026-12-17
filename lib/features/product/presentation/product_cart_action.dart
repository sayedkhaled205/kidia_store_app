import 'package:flutter/material.dart';

import '../../cart/domain/entities/cart_item.dart';
import '../../cart/presentation/adapters/product_purchase_selection.dart'
    as cart;
import '../application/product_detail_controller.dart';

/// Both product surfaces submit the same variation and handle a declined
/// quantity locally. Keep other errors intact, especially uncertain writes.
ProductAddToCartCallback productCartAction(
  cart.AddProductPurchaseSelection add,
) {
  return (selection) async {
    final result = await add(
      cart.ProductPurchaseSelection(
        productId: selection.variationId ?? selection.productId,
        catalogProductId: selection.productId,
        variantId: selection.variationId,
        quantity: selection.quantity,
        variation: [
          for (final entry in selection.selectedAttributes.entries)
            CartItemVariation(attribute: entry.key, value: entry.value),
        ],
      ),
    );
    if (result.succeeded) return;
    if (result.isStockError) throw const ProductStockUnavailable();
    throw StateError(result.message ?? 'Unable to add this item to the cart.');
  };
}

class ProductAddError extends StatelessWidget {
  const ProductAddError({required this.controller, super.key});

  final ProductDetailController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final message = controller.stockRejected && arabic
        ? 'الكمية المطلوبة غير متاحة.'
        : controller.addError;
    if (message == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Text(
        message,
        key: const Key('add-to-cart-error'),
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.error,
          fontSize: 12,
          fontWeight: FontWeight.w500,
          height: 1.35,
        ),
      ),
    );
  }
}
