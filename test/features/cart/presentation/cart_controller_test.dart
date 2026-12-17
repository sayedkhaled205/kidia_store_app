import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/core/live_updates/store_change_bus.dart';
import 'package:mobishop_store_app/features/cart/data/models/cart_model.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_error.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_item.dart';
import 'package:mobishop_store_app/features/cart/domain/repositories/cart_repository.dart';
import 'package:mobishop_store_app/features/cart/presentation/adapters/product_purchase_selection.dart';
import 'package:mobishop_store_app/features/cart/presentation/controllers/cart_controller.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_providers.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';

import '../data/cart_test_fixture.dart';

void main() {
  test('late refresh cannot overwrite a newer quantity mutation', () async {
    final repository = _FakeCartRepository();
    final container = _container(repository);
    addTearDown(container.dispose);
    final initial = await container.read(cartControllerProvider.future);
    repository.loadCompleter = Completer<Cart>();
    final controller = container.read(cartControllerProvider.notifier);
    final refresh = controller.refreshCart();
    await controller.updateQuantity(initial.cart.items.single, 3);
    repository.loadCompleter!.complete(_fixtureCart(quantity: 1));
    await refresh;
    expect(
      container
          .read(cartControllerProvider)
          .requireValue
          .cart
          .items
          .single
          .quantity,
      3,
    );
    expect(
      container.read(cartControllerProvider).requireValue.isRefreshing,
      false,
    );
  });
  test(
    'stock rejection refreshes basket and invalidates catalog without replaying add',
    () async {
      final repository = _FakeCartRepository();
      final container = _container(repository);
      addTearDown(container.dispose);
      await container.read(cartControllerProvider.future);
      var invalidations = 0;
      final subscription = container
          .read(storeCatalogChangeBusProvider)
          .catalogChanges
          .listen((_) => invalidations++);
      addTearDown(subscription.cancel);
      repository.current = _fixtureCart(quantity: 2);
      repository.addError = const CartRepositoryException(
        kind: CartFailureKind.invalidInput,
        message: 'Stock is reserved.',
        statusCode: 400,
        apiError: CartError(
          code: 'woocommerce_rest_product_partially_out_of_stock',
          message: 'Stock is reserved.',
        ),
      );
      final result = await container
          .read(cartControllerProvider.notifier)
          .addSelection(ProductPurchaseSelection(productId: 88));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(result.succeeded, false);
      expect(repository.addCalls, 1);
      expect(container.read(cartBadgeCountProvider), 2);
      expect(invalidations, 1);
      expect(result.message, 'Stock is reserved.');
      expect(result.isStockError, isTrue);
      final refreshed = container.read(cartControllerProvider).requireValue;
      expect(refreshed.lastErrorMessage, isNull);
      expect(refreshed.cart.items.single.quantityUnavailable, isFalse);
    },
  );
  test(
    'loads cart, exposes badge count, and keeps pending item state',
    () async {
      final _FakeCartRepository repository = _FakeCartRepository();
      final ProviderContainer container = _container(repository);
      addTearDown(container.dispose);

      final CartViewState initial = await container.read(
        cartControllerProvider.future,
      );
      expect(initial.cart.itemsCount, 1);
      expect(container.read(cartBadgeCountProvider), 1);

      repository.updateCompleter = Completer<Cart>();
      final Future<CartActionResult> operation = container
          .read(cartControllerProvider.notifier)
          .updateQuantity(initial.cart.items.single, 2);
      await Future<void>.delayed(Duration.zero);

      expect(
        container
            .read(cartControllerProvider)
            .requireValue
            .pendingItemKeys
            .single,
        'cart-key-1',
      );

      repository.updateCompleter!.complete(_fixtureCart(quantity: 2));
      expect((await operation).succeeded, isTrue);
      expect(container.read(cartBadgeCountProvider), 2);
      expect(
        container
            .read(cartControllerProvider)
            .requireValue
            .cart
            .items
            .single
            .quantity,
        2,
      );
    },
  );

  test('a rejected extra unit never replaces a real basket issue', () async {
    final repository = _FakeCartRepository()
      ..current = _fixtureCart(quantity: 2);
    final container = _container(repository);
    addTearDown(container.dispose);
    await container.read(cartControllerProvider.future);
    final json = cartJsonFixture(itemsCount: 2);
    json['items'][0]['quantity'] = 2;
    json['items'][0]['quantity_limits']['maximum'] = 1;
    json['errors'] = [
      {'code': 'stock', 'message': 'Only one &quot;Shirt&quot; is available.'},
    ];
    repository.current = CartModel.fromJson(json).toEntity();
    repository.addError = const CartRepositoryException(
      kind: CartFailureKind.invalidInput,
      message: 'Could not add another shirt.',
      apiError: CartError(code: 'out_of_stock', message: 'No more units.'),
    );
    final result = await container
        .read(cartControllerProvider.notifier)
        .addSelection(ProductPurchaseSelection(productId: 38));
    expect(result.isStockError, isTrue);
    final updated = container.read(cartControllerProvider).requireValue;
    expect(updated.lastErrorMessage, isNull);
    expect(updated.cart.items.single.quantityUnavailable, isTrue);
    expect(
      updated.cart.errors.single.message,
      'Only one "Shirt" is available.',
    );
    await Future<void>.delayed(Duration.zero);
  });

  test(
    'add limits are recognized by code independent of the message language',
    () async {
      final repository = _FakeCartRepository();
      final container = _container(repository);
      addTearDown(container.dispose);
      await container.read(cartControllerProvider.future);
      for (final code in [
        'quantity_exceeds_stock',
        'preview_quantity_limit',
        'quantity_limit_exceeded',
        'woocommerce_rest_product_too_many_in_cart',
        'woocommerce_rest_product_invalid_quantity',
        'readonly_quantity',
        'invalid_quantity',
        'invalid_variation',
      ]) {
        repository.addError = CartRepositoryException(
          kind: CartFailureKind.invalidInput,
          message: 'غير متاح',
          apiError: CartError(code: code, message: 'غير متاح'),
        );
        final result = await container
            .read(cartControllerProvider.notifier)
            .addSelection(ProductPurchaseSelection(productId: 38));
        expect(result.message, 'غير متاح');
        expect(result.isStockError, code != 'invalid_variation', reason: code);
        expect(
          container.read(cartControllerProvider).requireValue.lastErrorMessage,
          isNull,
        );
      }
      await Future<void>.delayed(Duration.zero);
    },
  );

  test('uses server-authoritative cart after a conflict', () async {
    final Cart serverCart = _fixtureCart(quantity: 3);
    final _FakeCartRepository repository = _FakeCartRepository(
      updateError: CartRepositoryException(
        kind: CartFailureKind.conflict,
        message: 'The item changed in the store.',
        statusCode: 409,
        serverCart: serverCart,
      ),
    );
    final ProviderContainer container = _container(repository);
    addTearDown(container.dispose);
    final CartViewState initial = await container.read(
      cartControllerProvider.future,
    );

    final CartActionResult result = await container
        .read(cartControllerProvider.notifier)
        .updateQuantity(initial.cart.items.single, 2);

    expect(result.succeeded, isFalse);
    expect(result.message, 'The item changed in the store.');
    expect(
      container
          .read(cartControllerProvider)
          .requireValue
          .cart
          .items
          .single
          .quantity,
      3,
    );
  });

  test('addition waits for bootstrap and runs once', () async {
    final repository = _FakeCartRepository();
    repository.loadCompleter = Completer<Cart>();
    final container = _container(repository);
    addTearDown(container.dispose);
    final operation = container
        .read(cartControllerProvider.notifier)
        .addSelection(ProductPurchaseSelection(productId: 88, quantity: 1));
    await Future<void>.delayed(Duration.zero);
    expect(repository.addCalls, 0);
    repository.loadCompleter!.complete(repository.current);
    expect((await operation).succeeded, isTrue);
    expect(repository.addCalls, 1);
  });

  test('bootstrap failure is reported without adding', () async {
    final repository = _FakeCartRepository();
    repository.loadCompleter = Completer<Cart>();
    final container = _container(repository);
    addTearDown(container.dispose);
    final operation = container
        .read(cartControllerProvider.notifier)
        .addSelection(ProductPurchaseSelection(productId: 88, quantity: 1));
    repository.loadCompleter!.completeError(
      const CartRepositoryException(
        kind: CartFailureKind.unknown,
        message: 'Cart service unavailable.',
      ),
    );
    final result = await operation;
    expect(result.succeeded, isFalse);
    expect(result.message, 'Cart service unavailable.');
    expect(repository.addCalls, 0);
  });

  test('product purchase adapter forwards a variation selection', () async {
    final _FakeCartRepository repository = _FakeCartRepository();
    final ProviderContainer container = _container(repository);
    addTearDown(container.dispose);
    await container.read(cartControllerProvider.future);

    final AddProductPurchaseSelection addSelection = container.read(
      addProductPurchaseSelectionProvider,
    );
    final CartActionResult result = await addSelection(
      ProductPurchaseSelection(
        productId: 88,
        quantity: 2,
        variation: const <CartItemVariation>[
          CartItemVariation(attribute: 'pa_size', value: 'large'),
        ],
      ),
    );

    expect(result.succeeded, isTrue);
    expect(repository.lastAddedProductId, 88);
    expect(repository.lastAddedQuantity, 2);
    expect(repository.lastVariation.single.attribute, 'pa_size');
    expect(repository.lastVariation.single.value, 'large');
  });
}

ProviderContainer _container(CartRepository repository) {
  final container = ProviderContainer(
    overrides: [cartRepositoryProvider.overrideWithValue(repository)],
  );
  // This fixture represents a mounted cart consumer. An unobserved
  // auto-disposed controller must not be expected to retain a pending mutation.
  container.listen(cartControllerProvider, (previous, next) {});
  return container;
}

class _FakeCartRepository implements CartRepository {
  _FakeCartRepository({this.updateError}) : current = _fixtureCart();

  Cart current;
  final CartRepositoryException? updateError;
  CartRepositoryException? addError;
  Completer<Cart>? updateCompleter;
  Completer<Cart>? loadCompleter;
  int addCalls = 0;
  int? lastAddedProductId;
  int? lastAddedQuantity;
  List<CartItemVariation> lastVariation = const <CartItemVariation>[];

  @override
  Future<Cart> getCart() async =>
      loadCompleter == null ? current : await loadCompleter!.future;

  @override
  Future<Cart> addItem({
    required int productId,
    int quantity = 1,
    List<CartItemVariation> variation = const <CartItemVariation>[],
  }) async {
    addCalls += 1;
    if (addError != null) throw addError!;
    lastAddedProductId = productId;
    lastAddedQuantity = quantity;
    lastVariation = variation;
    return current;
  }

  @override
  Future<Cart> updateItem({required String key, required int quantity}) async {
    if (updateError != null) {
      throw updateError!;
    }
    if (updateCompleter != null) {
      current = await updateCompleter!.future;
      return current;
    }
    current = _fixtureCart(quantity: quantity);
    return current;
  }

  @override
  Future<Cart> removeItem(String key) async {
    current = _fixtureCart(empty: true);
    return current;
  }

  @override
  Future<Cart> applyCoupon(String code) async {
    current = _fixtureCart(couponCode: code);
    return current;
  }

  @override
  Future<Cart> removeCoupon(String code) async {
    current = _fixtureCart(includeCoupon: false);
    return current;
  }
}

Cart _fixtureCart({
  int quantity = 1,
  bool empty = false,
  bool includeCoupon = true,
  String couponCode = 'save10',
}) {
  final Map<String, dynamic> json = cartJsonFixture(
    itemsCount: empty ? 0 : quantity,
  );
  if (empty) {
    json['items'] = <dynamic>[];
    json['coupons'] = <dynamic>[];
  } else {
    final Map<String, dynamic> item =
        (json['items'] as List<dynamic>).single as Map<String, dynamic>;
    item['quantity'] = quantity;
    item['images'] = <dynamic>[];
    if (!includeCoupon) {
      json['coupons'] = <dynamic>[];
    } else {
      final Map<String, dynamic> coupon =
          (json['coupons'] as List<dynamic>).single as Map<String, dynamic>;
      coupon['code'] = couponCode;
    }
  }
  return CartModel.fromJson(json).toEntity();
}
