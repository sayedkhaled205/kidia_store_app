import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/cart/data/network/cart_token_store.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart.dart';
import 'package:mobishop_store_app/features/checkout/application/checkout_controller.dart';
import 'package:mobishop_store_app/features/checkout/data/network/checkout_api_transport.dart';
import 'package:mobishop_store_app/features/checkout/data/network/checkout_safety_transport.dart';
import 'package:mobishop_store_app/features/checkout/data/repositories/store_api_checkout_repository.dart';
import 'package:mobishop_store_app/features/checkout/data/storage/checkout_pending_attempt_store.dart';
import 'package:mobishop_store_app/features/checkout/domain/entities/checkout_address.dart';
import 'package:mobishop_store_app/features/checkout/domain/repositories/checkout_repository.dart';
import 'package:mobishop_store_app/features/checkout/presentation/checkout_screen.dart';

import '../support/checkout_test_data.dart';

class _Reads extends FakeCheckoutTransport implements CheckoutSafetyTransport {
  final tokens = MemoryCartTokenStore();
  final config = Completer<CheckoutApiResponse>();
  final safety = Completer<CheckoutApiResponse>();
  int guards = 0;
  @override
  Future<CheckoutApiResponse> loadConfiguration() {
    configurationCalls++;
    return config.future;
  }

  @override
  Future<CheckoutApiResponse> loadCapabilities() {
    guards++;
    return safety.future;
  }

  @override
  Future<CheckoutApiResponse> recoverAttempt({
    required String idempotencyKey,
    String? cartToken,
  }) => throw StateError('Unexpected recovery');

  StoreApiCheckoutRepository repo(
    FakeCheckoutCartRepository cart, {
    bool Function()? current,
    MemoryCheckoutPendingAttemptStore? store,
  }) => StoreApiCheckoutRepository(
    cartRepository: cart,
    cartTokenStore: tokens,
    currentSessionIsValid: current,
    pendingAttemptStore: store,
    customerId: 15,
    transport: this,
    safetyTransport: this,
    requireServerSafety: true,
    requireMerchantConfiguration: true,
  );
}

const _config = CheckoutApiResponse(
  statusCode: 200,
  data: {
    'version': 8,
    'renderer': 'native',
    'payment_methods': [
      {'id': 'cod', 'title': 'Courier', 'native_adapter': 'offline'},
    ],
    'fields': [
      {
        'key': 'billing_first_name',
        'group': 'billing',
        'type': 'text',
        'label': 'Name',
        'required': true,
        'enabled': true,
      },
    ],
  },
);
const _protected = CheckoutApiResponse(
  statusCode: 200,
  data: {
    'protocol': 50,
    'enforced': true,
    'checkout_route': '/wc/store/v1/checkout',
    'recovery_route': '/mobishop/v1/customer/checkout-attempts/{key}',
    'guest_checkout': false,
    'automatic_replay': false,
    'qa_isolation': false,
  },
);

class _Shipping extends FakeCheckoutRepository
    implements CheckoutShippingRepository {
  _Shipping({this.firstQuote});

  final Completer<Cart>? firstQuote;
  final destinations = <CheckoutAddress>[];

  @override
  Future<Cart> quoteShipping({
    required CheckoutAddress billingAddress,
    required CheckoutAddress shippingAddress,
  }) async {
    destinations.add(shippingAddress);
    if (destinations.length == 1 && firstQuote != null) {
      return firstQuote!.future;
    }
    return state.cart;
  }

  @override
  Future<Cart> selectShippingRate({
    required int packageId,
    required String rateId,
  }) => throw StateError('Unexpected rate selection');
}

void main() {
  testWidgets(
    'stored address starts pricing immediately, edits still coalesce',
    (tester) async {
      final repo = _Shipping();
      final controller = CheckoutController(repository: repo);
      addTearDown(controller.dispose);
      await controller.load();
      await tester.pump(const Duration(milliseconds: 1));
      expect(repo.destinations, hasLength(1));
      expect(controller.shippingQuoteCurrent, isTrue);
      for (final city in ['Le', 'Leeds']) {
        controller.updateBillingAddress(
          controller.billingAddress.copyWith(city: city),
        );
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(repo.destinations, hasLength(1));
      expect(controller.shippingQuoteCurrent, isFalse);
      await tester.pump(const Duration(milliseconds: 250));
      expect(repo.destinations, hasLength(2));
      expect(repo.destinations.last.city, 'Leeds');
      expect(controller.shippingQuoteCurrent, isTrue);
    },
  );
  for (final timerAlreadyFired in [false, true]) {
    testWidgets('a late initial quote honors the latest edit delay '
        '(another timer already fired: $timerAlreadyFired)', (tester) async {
      final first = Completer<Cart>();
      final repo = _Shipping(firstQuote: first);
      final controller = CheckoutController(repository: repo);
      addTearDown(controller.dispose);
      await controller.load();
      await tester.pump(const Duration(milliseconds: 1));
      expect(repo.destinations, hasLength(1));

      if (timerAlreadyFired) {
        // This timer is now waiting for the initial request to finish.
        controller.updateBillingAddress(
          controller.billingAddress.copyWith(city: 'Le'),
        );
        await tester.pump(const Duration(milliseconds: 500));
        expect(repo.destinations, hasLength(1));
      }
      controller.updateBillingAddress(
        controller.billingAddress.copyWith(city: 'Leeds'),
      );
      await tester.pump(const Duration(milliseconds: 100));
      first.complete(repo.state.cart);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 399));
      expect(repo.destinations, hasLength(1));
      expect(controller.shippingQuoteCurrent, isFalse);
      expect(controller.canSubmit, isFalse);

      await tester.pump(const Duration(milliseconds: 1));
      expect(repo.destinations, hasLength(2));
      expect(repo.destinations.last.city, 'Leeds');
      expect(controller.shippingQuoteCurrent, isTrue);
      await tester.pump(const Duration(milliseconds: 500));
      expect(repo.destinations, hasLength(2));
    });
  }

  testWidgets('an elapsed edit delay queues one quote behind a slow request', (
    tester,
  ) async {
    final first = Completer<Cart>();
    final repo = _Shipping(firstQuote: first);
    final controller = CheckoutController(repository: repo);
    addTearDown(controller.dispose);
    await controller.load();
    await tester.pump(const Duration(milliseconds: 1));
    controller.updateBillingAddress(
      controller.billingAddress.copyWith(city: 'York'),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(repo.destinations, hasLength(1));
    first.complete(repo.state.cart);
    await tester.pump();
    expect(repo.destinations, hasLength(2));
    expect(repo.destinations.last.city, 'York');
    expect(controller.shippingQuoteCurrent, isTrue);

    controller.updateBillingAddress(
      controller.billingAddress.copyWith(city: 'Bath'),
    );
    await controller.refreshShipping();
    expect(repo.destinations, hasLength(3));
    expect(repo.destinations.last.city, 'Bath');
    await tester.pump(const Duration(milliseconds: 500));
    expect(repo.destinations, hasLength(3));
  });

  testWidgets('unverified protection allows quotes but blocks submission', (
    tester,
  ) async {
    final reads = _Reads();
    reads.tokens.write('fixture-token');
    reads.config.complete(_config);
    reads.safety.complete(const CheckoutApiResponse(statusCode: 503, data: {}));
    final controller = CheckoutController(
      repository: reads.repo(FakeCheckoutCartRepository(cart: checkoutCart())),
    );
    addTearDown(controller.dispose);
    await controller.load();
    await tester.pump(const Duration(milliseconds: 1));
    expect(reads.updateCustomerCalls, 1);
    expect(controller.shippingQuoteCurrent, isTrue);
    expect(controller.canSubmit, isFalse);
    expect(await controller.submit(), isNull);
    expect(controller.submitError, contains('protected checkout'));
    expect(reads.calls, 0);
  });

  test(
    'all reads start after the pending check and before cart completion',
    () async {
      final reads = _Reads();
      final block = Completer<void>();
      final cart = FakeCheckoutCartRepository(
        cart: checkoutCart(),
        onGetCart: () async {
          await block.future;
          return checkoutCart();
        },
      );
      final ready = reads.repo(cart).loadCheckout();
      await Future<void>.delayed(Duration.zero);
      final started = [
        cart.getCartCalls,
        reads.configurationCalls,
        reads.guards,
      ];
      reads.config.complete(_config);
      reads.safety.complete(_protected);
      block.complete();
      final view = await ready;
      expect(started, [1, 1, 1]);
      expect(view.serverSafetyEnforced, isTrue);
      expect(view.cart.itemsCount, 2);
      expect(view.paymentMethodLabel('cod'), 'Courier');
      expect(reads.calls, 0);
    },
  );

  test('failure to confirm protection keeps the form read only', () async {
    final reads = _Reads();
    reads.config.complete(_config);
    reads.safety.complete(const CheckoutApiResponse(statusCode: 503, data: {}));
    final view = await reads
        .repo(FakeCheckoutCartRepository(cart: checkoutCart()))
        .loadCheckout();
    expect(view.serverSafetyRequired, isTrue);
    expect(view.serverSafetyEnforced, isFalse);
    expect(reads.calls, 0);
  });

  test(
    'session changes discard the entire response without submitting',
    () async {
      var active = true;
      final reads = _Reads();
      final view = reads
          .repo(
            FakeCheckoutCartRepository(cart: checkoutCart()),
            current: () => active,
          )
          .loadCheckout();
      await Future<void>.delayed(Duration.zero);
      active = false;
      reads.config.complete(_config);
      reads.safety.complete(_protected);
      await expectLater(view, throwsA(isA<CheckoutRepositoryException>()));
      expect(reads.calls, 0);
    },
  );

  test('invalid configuration cannot produce an actionable form', () async {
    final reads = _Reads();
    reads.config.complete(const CheckoutApiResponse(statusCode: 200, data: {}));
    reads.safety.complete(_protected);
    await expectLater(
      reads
          .repo(FakeCheckoutCartRepository(cart: checkoutCart()))
          .loadCheckout(),
      throwsA(
        isA<CheckoutRepositoryException>().having(
          (e) => e.kind,
          'kind',
          CheckoutFailureKind.configuration,
        ),
      ),
    );
    expect(reads.calls, 0);
  });

  testWidgets(
    'first authenticated checkout with controlled 600/450/300 ms reads',
    (tester) async {
      final transport = _TimedReads();
      final cart = FakeCheckoutCartRepository(
        cart: checkoutCart(),
        onGetCart: () async {
          await Future<void>.delayed(const Duration(milliseconds: 600));
          transport.tokens.write('fixture-token');
          return checkoutCart();
        },
      );
      final repository = transport.repo(cart);
      tester.view.physicalSize = const Size(400, 3400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: CheckoutScreen(repository: repository)),
        ),
      );
      final button = find.byKey(const Key('checkout-place-order'));
      var elapsed = 0;
      while (elapsed < 2000 &&
          (button.evaluate().isEmpty ||
              find.byType(EditableText).evaluate().isEmpty)) {
        await tester.pump(const Duration(milliseconds: 25));
        elapsed += 25;
      }
      debugPrint('Checkout synthetic ready ${elapsed}ms');
      expect(button, findsOneWidget);
      expect(find.byType(EditableText), findsWidgets);
      await tester.pump(const Duration(milliseconds: 1));
      expect(transport.updateCustomerCalls, 1);
      expect(transport.cartTokens, ['fixture-token']);
      expect(transport.calls, 0);
      expect(cart.getCartCalls, 1);
      expect(transport.guards, 1);
      expect(transport.configurationCalls, 1);
      expect(elapsed, lessThanOrEqualTo(700));
    },
  );
}

class _TimedReads extends _Reads {
  @override
  Future<CheckoutApiResponse> loadConfiguration() async {
    configurationCalls++;
    await Future<void>.delayed(const Duration(milliseconds: 450));
    return _config;
  }

  @override
  Future<CheckoutApiResponse> loadCapabilities() async {
    guards++;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return _protected;
  }
}
