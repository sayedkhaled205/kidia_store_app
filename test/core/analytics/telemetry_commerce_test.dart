import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_commerce.dart';
import 'package:mobishop_store_app/features/cart/data/models/cart_model.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart.dart';
import 'package:mobishop_store_app/features/checkout/domain/entities/checkout_order_result.dart';
import '../../features/cart/data/cart_test_fixture.dart';

Cart cart({int quantity = 1, int product = 38, String currency = 'KWD'}) {
  final json = cartJsonFixture();
  final item = (json['items'] as List).single as Map<String, dynamic>;
  item['quantity'] = quantity;
  item['id'] = product;
  (item['totals'] as Map)['currency_code'] = currency;
  return CartModel.fromJson(json).toEntity();
}

void main() {
  test('commerce values use discounted item amounts, not shipping or tax', () {
    final event = telemetryCart('begin_checkout', cart())!;
    expect(event.valid, true);
    expect(event.currency, 'KWD');
    expect(event.value, 1.53);
    expect(event.items.single.id, '38');
    expect(event.items.single.price, 1.53);
  });
  test(
    'add events include only successfully added quantity, no decrease or refresh',
    () {
      expect(telemetryAdded(cart(quantity: 2), cart(quantity: 2)), isNull);
      expect(telemetryAdded(cart(quantity: 2), cart(quantity: 1)), isNull);
      final event = telemetryAdded(cart(quantity: 2), cart(quantity: 5))!;
      expect(event.items.single.quantity, 3);
      expect(event.value, closeTo(5.4, .00001));
    },
  );
  test(
    'invalid product, mixed currencies and invalid order IDs are refused',
    () {
      // Invalid API products are rejected by the shared cart parser before
      // they can reach either checkout or measurement.
      expect(() => cart(product: 0), throwsFormatException);
      expect(telemetryCart('begin_checkout', cart(currency: 'EGP')), isNull);
      expect(telemetryCart('purchase', cart(), orderId: 0), isNull);
    },
  );
  test(
    'only authoritative paid processing or completed receipt counts as purchase',
    () {
      for (final status in [
        'pending',
        'on-hold',
        'failed',
        'cancelled',
        'refunded',
      ]) {
        final result = CheckoutOrderResult(
          orderId: 17,
          status: status,
          paymentStatus: 'success',
        );
        expect(telemetryOrder(result, cart(), 'card'), isNull);
      }
      for (final payment in ['pending', 'failed', '']) {
        final result = CheckoutOrderResult(
          orderId: 17,
          status: 'processing',
          paymentStatus: payment,
        );
        expect(telemetryOrder(result, cart(), 'card'), isNull);
      }
      const paid = CheckoutOrderResult(
        orderId: 17,
        status: 'completed',
        paymentStatus: 'success',
      );
      for (final method in ['cod', 'bacs', 'cheque']) {
        expect(telemetryOrder(paid, cart(), method), isNull);
      }
      final redirected = CheckoutOrderResult(
        orderId: 17,
        status: 'processing',
        paymentStatus: 'success',
        redirectUri: Uri.https('payments.test'),
      );
      expect(telemetryOrder(redirected, cart(), 'card'), isNull);
      final event = telemetryOrder(paid, cart(), 'card')!;
      expect(event.valid, true);
      expect(event.transactionId, '17');
      expect(event.value, 1.53);
    },
  );
}
