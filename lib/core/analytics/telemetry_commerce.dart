import 'dart:math' as math;
import '../../features/cart/domain/entities/cart.dart';
import '../../features/catalog/domain/entities/catalog_product.dart';
import '../../features/checkout/domain/entities/checkout_order_result.dart';
import 'telemetry_policy.dart';

double? telemetryAmount(String minor, int units) {
  if (!RegExp(r'^\d{1,15}$').hasMatch(minor) || units < 0 || units > 6) {
    return null;
  }
  return int.parse(minor) / math.pow(10, units);
}

CommerceTelemetryEvent? telemetryProduct(CatalogProduct product) {
  final value = telemetryAmount(
    product.prices.priceMinor,
    product.prices.currencyMinorUnit,
  );
  if (value == null || product.id <= 0) return null;
  return CommerceTelemetryEvent(
    name: 'view_item',
    currency: product.prices.currencyCode,
    value: value,
    items: [
      CommerceTelemetryItem(id: '${product.id}', price: value, quantity: 1),
    ],
  );
}

CommerceTelemetryEvent? telemetryCart(String event, Cart cart, {int? orderId}) {
  if (orderId != null && orderId <= 0) return null;
  // GA ecommerce value excludes shipping/tax: sum discounted item lines.
  final items = <CommerceTelemetryItem>[];
  var value = 0.0;
  for (final item in cart.items) {
    final line = telemetryAmount(
      item.totals.totalMinor,
      item.totals.currency.minorUnit,
    );
    if (line == null ||
        item.productId <= 0 ||
        item.quantity <= 0 ||
        item.totals.currency.code != cart.totals.currency.code) {
      return null;
    }
    value += line;
    items.add(
      CommerceTelemetryItem(
        id: '${item.productId}',
        price: line / item.quantity,
        quantity: item.quantity,
      ),
    );
  }
  if (event == 'purchase' && cart.totals.totalEstimated) return null;
  return CommerceTelemetryEvent(
    name: event,
    currency: cart.totals.currency.code,
    value: value,
    items: items,
    transactionId: orderId == null ? null : '$orderId',
  );
}

CommerceTelemetryEvent? telemetryOrder(
  CheckoutOrderResult result,
  Cart cart,
  String paymentMethod,
) {
  if (result.paymentStatus != 'success' ||
      result.requiresRedirect ||
      !const {'processing', 'completed'}.contains(result.status) ||
      const {'cod', 'bacs', 'cheque'}.contains(paymentMethod)) {
    return null;
  }
  return telemetryCart('purchase', cart, orderId: result.orderId);
}

CommerceTelemetryEvent? telemetryAdded(Cart before, Cart after) {
  final items = <CommerceTelemetryItem>[];
  var value = 0.0;
  for (final item in after.items) {
    final old = before.items
        .where((previous) => previous.key == item.key)
        .firstOrNull;
    final added = item.quantity - (old?.quantity ?? 0);
    if (added <= 0) continue;
    final price = telemetryAmount(
      item.prices.priceMinor,
      item.prices.currency.minorUnit,
    );
    if (price == null ||
        item.productId <= 0 ||
        item.prices.currency.code != after.totals.currency.code) {
      return null;
    }
    value += price * added;
    items.add(
      CommerceTelemetryItem(
        id: '${item.productId}',
        price: price,
        quantity: added,
      ),
    );
  }
  return items.isEmpty
      ? null
      : CommerceTelemetryEvent(
          name: 'add_to_cart',
          currency: after.totals.currency.code,
          value: value,
          items: items,
        );
}
