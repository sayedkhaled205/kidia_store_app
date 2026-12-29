import '../../../support/viewport_rotation.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/compact_family_provider.dart';
import 'package:mobishop_store_app/core/app_design/app_ui_controls.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/cart/data/models/cart_model.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_error.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_item.dart';
import 'package:mobishop_store_app/features/cart/domain/repositories/cart_repository.dart';
import 'package:mobishop_store_app/features/cart/presentation/cart_screen.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_providers.dart';

import '../data/cart_test_fixture.dart';

void main() {
  test(
    'ignores malformed or duplicate notices without changing cart totals',
    () {
      final json = cartJsonFixture();
      final amount = {
        'id': 'a',
        'title': 'Sample',
        'kind': 'amount',
        'status': 'progress',
      };
      json['extensions'] = {
        'woomobile': {
          'offers': [
            null,
            4,
            {},
            amount,
            {...amount, 'target': 0, 'current': 0},
            {...amount, 'target': 200, 'current': -1},
            {...amount, 'target': '200', 'current': '77'},
            {...amount, 'target': '200', 'current': '78'},
          ],
        },
      };
      final cart = CartModel.fromJson(json).toEntity();
      expect(cart.totals.priceMinor, '8256');
      expect(cart.offers.single.current, BigInt.from(77));
    },
  );

  testWidgets('cart offer popup copies and applies only on explicit taps', (
    tester,
  ) async {
    final repository = _OfferRepository()
      ..current = _popupCart([
        _notice(
          'welcome',
          display: {'show_popup': true, 'show_apply': true, 'show_code': true},
        ),
      ]);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await _pumpCart(tester, repository);
    await tester.pumpAndSettle();
    final popup = find.byKey(const Key('cart-offer-popup'));
    expect(popup, findsOneWidget);
    expect(repository.appliedCoupons, isEmpty);
    await tester.tap(find.descendant(of: popup, matching: find.text('SEASON')));
    await tester.pumpAndSettle();
    expect(copied, 'SEASON');
    expect(repository.appliedCoupons, isEmpty);
    await tester.tap(
      find.descendant(of: popup, matching: find.text('Apply offer')),
    );
    await tester.pumpAndSettle();
    expect(repository.appliedCoupons, ['SEASON']);
    expect(popup, findsNothing);
    expect(find.text('Offer applied'), findsOneWidget);
  });

  testWidgets('one RTL popup per campaign and session, even on re-entry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 650);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = _WidgetCartRepository(
      current: _popupCart([
        _notice('off', display: {'show_popup': false}),
        _notice('malformed', display: {'show_popup': 'true'}),
        _notice(
          'hidden',
          status: 'applied',
          display: {'show_popup': true, 'show_success': false},
        ),
        _notice('gift', status: 'applied'),
        _notice('goal', status: 'progress'),
      ]),
    );
    await _pumpCart(tester, repository, locale: const Locale('ar'));
    await tester.pumpAndSettle();
    final popup = find.byKey(const Key('cart-offer-popup'));
    Finder inside(String text) =>
        find.descendant(of: popup, matching: find.text(text));
    expect(popup, findsOneWidget);
    expect(inside('off'), findsNothing);
    expect(inside('malformed'), findsNothing);
    expect(inside('hidden'), findsNothing);
    expect(inside('تم تطبيق العرض'), findsOneWidget);
    expect(inside('باقي قطعة واحدة'), findsOneWidget);
    expect(inside('SEASON'), findsNothing);
    await tester.tap(
      find.descendant(of: popup, matching: find.byType(CloseButton)),
    );
    await tester.pumpAndSettle();
    expect(popup, findsNothing);
    expect(find.text('باقي قطعة واحدة'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cart-refresh-button')));
    await tester.pumpAndSettle();
    expect(popup, findsNothing);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute<void>(builder: (_) => const CartScreen()));
    await tester.pumpAndSettle();
    expect(popup, findsNothing);
    // A refresh during shopping must not interrupt the customer. Its cached
    // offer must also be checked again when a new cart screen opens.
    repository.current = _popupCart([_notice('stale')]);
    await tester.tap(find.byKey(const Key('cart-refresh-button')));
    await tester.pumpAndSettle();
    expect(find.text('stale'), findsOneWidget);
    expect(popup, findsNothing);
    repository.current = _popupCart([_notice('gift'), _notice('new')]);
    navigator.push(MaterialPageRoute<void>(builder: (_) => const CartScreen()));
    await tester.pumpAndSettle();
    expect(inside('gift'), findsNothing);
    expect(inside('stale'), findsNothing);
    expect(inside('new'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(popup, findsNothing);
    expect(repository.appliedCoupons, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'slow cart response cannot cover another route or consume popup',
    (tester) async {
      final pending = Completer<Cart>();
      await _pumpCart(tester, _WidgetCartRepository(getCompleter: pending));
      await tester.pump();
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Other page')),
        ),
      );
      await tester.pumpAndSettle();
      pending.complete(_popupCart([_notice('welcome')]));
      await tester.pumpAndSettle();
      final popup = find.byKey(const Key('cart-offer-popup'));
      expect(find.text('Other page'), findsOneWidget);
      expect(popup, findsNothing);
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const CartScreen()),
      );
      await tester.pumpAndSettle();
      expect(popup, findsOneWidget);
    },
  );

  testWidgets(
    'quantity threshold, one-tap offer, server confirmation and removal',
    (tester) async {
      final repository = _OfferRepository();
      await _pumpCart(tester, repository);
      await tester.pumpAndSettle();
      final apply = find.byKey(const Key('apply-offer-season'));
      expect(find.text('Add 1 more item'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        .5,
      );
      expect(apply, findsNothing);
      await tester.tap(find.byKey(const Key('increase-cart-key-1')));
      await tester.pumpAndSettle();
      expect(repository.appliedCoupons, isEmpty);
      expect(find.text('Offer applied'), findsNothing);
      expect(find.text('SEASON'), findsNothing);

      repository.reject = true;
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(find.text('Coupon expired'), findsOneWidget);
      expect(find.text('Offer applied'), findsNothing);

      repository.reject = false;
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(repository.appliedCoupons, ['SEASON', 'SEASON']);
      expect(find.text('Offer applied'), findsOneWidget);
      expect(apply, findsNothing);
      expect(find.text('SEASON'), findsNothing);
      final chip = find.byKey(const Key('coupon-season'));
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      expect(find.text('Coupon applied'), findsOneWidget);
      await tester.tap(
        find.descendant(of: chip, matching: find.byIcon(Icons.clear)),
      );
      await tester.pumpAndSettle();
      expect(repository.removed, ['season']);
      await tester.drag(_cartBodyScrollable(), const Offset(0, 800));
      await tester.pumpAndSettle();
      expect(find.text('Offer applied'), findsNothing);
      expect(apply, findsOneWidget);
    },
  );

  testWidgets(
    'RTL shows server-qualified minor units and alternate styles on narrow screens',
    (tester) async {
      tester.view.physicalSize = const Size(320, 990);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final json = cartJsonFixture();
      json['items'][0]['images'] = [];
      json['coupons'][0]['code'] = 'wmauto-0123456789abcdef';
      json['extensions'] = {
        'woomobile': {
          'automatic_codes': ['wmauto-0123456789abcdef'],
          'offers': [
            {
              'id': 'gift',
              'title': 'هدية',
              'kind': 'none',
              'status': 'applied',
            },
            {
              'id': 'value',
              'title': 'Value',
              'title_ar': 'خصم على المشتريات',
              'kind': 'amount',
              'current': 2300,
              'target': 10999,
              'status': 'progress',
              'display': {'style': 'banner', 'accent': '#156749'},
            },
            {
              'id': 'hidden',
              'title': 'Hidden',
              'kind': 'none',
              'status': 'applied',
              'display': {'show_success': false},
            },
            {
              'id': 'qty',
              'title': 'كمية',
              'kind': 'quantity',
              'current': 1,
              'target': 3,
              'status': 'progress',
              'display': {'style': 'compact', 'show_progress': false},
            },
            {
              'id': 'code',
              'title': 'رمز',
              'kind': 'none',
              'status': 'eligible',
              'code': 'PUBLIC',
              'display': {'show_code': true, 'show_apply': false},
            },
          ],
        },
      };
      await _pumpCart(
        tester,
        _WidgetCartRepository(current: CartModel.fromJson(json).toEntity()),
        locale: const Locale('ar'),
      );
      await tester.pumpAndSettle();
      expect(find.text('خصم على المشتريات'), findsOneWidget);
      expect(find.text('تم تطبيق العرض'), findsOneWidget);
      expect(find.textContaining('8.699 د.ك'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .color,
        const Color(0xff156749),
      );
      await tester.tap(find.text('باقي العروض (2)'));
      await tester.pumpAndSettle();
      expect(find.text('كمية'), findsOneWidget);
      expect(find.text('باقي قطعتين'), findsNothing);
      expect(find.text('Hidden'), findsNothing);
      expect(find.text('PUBLIC'), findsOneWidget);
      expect(find.text('تطبيق العرض'), findsNothing);
      final auto = find.byKey(const Key('coupon-wmauto-0123456789abcdef'));
      await tester.scrollUntilVisible(
        auto,
        170,
        scrollable: _cartBodyScrollable(),
      );
      await tester.pumpAndSettle();
      expect(find.text('خصم تلقائي'), findsOneWidget);
      expect(tester.widget<InputChip>(auto).onDeleted, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  viewportRotationTests(
    'Cart',
    (tester, size) => _pumpCart(tester, _WidgetCartRepository()),
  );
  testWidgets(
    'reopening a retained basket checks its lines and clears resolved warnings',
    (tester) async {
      final repository = _WidgetCartRepository(current: _cart(quantity: 2));
      await _pumpCart(tester, repository);
      await tester.pumpAndSettle();
      expect(repository.getCalls, 1);
      expect(find.text('Low stock'), findsOneWidget);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      final json = cartJsonFixture(itemsCount: 2);
      json['items'][0]['quantity'] = 2;
      json['items'][0]['quantity_limits']['maximum'] = 1;
      json['items'][0]['images'] = <dynamic>[];
      repository.current = CartModel.fromJson(json).toEntity();
      unawaited(
        navigator.push<void>(
          MaterialPageRoute<void>(builder: (_) => const CartScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(repository.getCalls, 2);
      const warning = 'Requested quantity no longer available';
      expect(find.text(warning), findsOneWidget);
      repository.current = _cart(quantity: 2);
      await tester.tap(find.byKey(const Key('cart-refresh-button')));
      await tester.pumpAndSettle();
      expect(find.text(warning), findsNothing);
      expect(repository.getCalls, 3);
    },
  );
  testWidgets('WooCommerce quantity limit disables the cart increase button', (
    tester,
  ) async {
    final json = cartJsonFixture();
    final item =
        (json['items'] as List<dynamic>).single as Map<String, dynamic>;
    (item['quantity_limits'] as Map<String, dynamic>)['maximum'] = 1;
    item['images'] = <dynamic>[];
    final repository = _WidgetCartRepository(
      current: CartModel.fromJson(json).toEntity(),
    );
    await _pumpCart(tester, repository);
    await tester.pumpAndSettle();

    final increase = find.byKey(const Key('increase-cart-key-1'));
    expect(tester.widget<IconButton>(increase).onPressed, isNull);
    await tester.tap(increase);
    await tester.pumpAndSettle();
    expect(repository.updatedQuantities, isEmpty);
  });
  testWidgets(
    'published cart layout and sizes update mounted UI and preserve coupon input',
    (tester) async {
      final publication = ValueNotifier(AppUiControls.defaults);
      addTearDown(publication.dispose);
      final repository = _WidgetCartRepository();
      await _pumpCart(tester, repository, publication: publication);
      await tester.pumpAndSettle();
      final state = tester.state(find.byType(CartScreen));
      final gets = repository.getCalls;
      publication.value = AppUiControls.fromJson({
        'cart_layout': 'compact',
        'cart_item_image_width': 80,
        'cart_item_image_height': 100,
        'cart_item_image_radius': 0,
        'cart_item_name_size': 20,
        'cart_item_name_lines': 3,
        'cart_checkout_button_height': 60,
        'cart_coupon_display': 'expanded',
        'cart_item_gap': 23,
        'cart_summary_display': 'expanded',
        'cart_checkout_button_font_size': 19,
        'cart_checkout_button_radius': 21,
        'cart_checkout_en': 'Review basket',
      });
      await tester.pumpAndSettle();
      expect(find.text('Bag (1)'), findsOneWidget);
      expect(tester.state(find.byType(CartScreen)), same(state));
      expect(
        tester.getSize(find.byType(AppNetworkImageError)),
        const Size(80, 100),
      );
      expect(tester.widget<Text>(find.text('Test product')).maxLines, 3);
      expect(
        tester.widget<Text>(find.text('Test product')).style?.fontSize,
        20,
      );
      expect(
        tester.getSize(find.byKey(const Key('checkout-button'))).height,
        60,
      );
      expect(find.text('Review basket'), findsOneWidget);
      final style = tester
          .widget<FilledButton>(find.byKey(const Key('checkout-button')))
          .style!;
      expect(style.textStyle!.resolve({})?.fontSize, 19);
      expect(
        (style.shape!.resolve({}) as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(21),
      );
      final imageClip = find
          .ancestor(
            of: find.byType(AppNetworkImageError),
            matching: find.byType(ClipRRect),
          )
          .first;
      expect(
        tester.widget<ClipRRect>(imageClip).borderRadius,
        BorderRadius.zero,
      );
      final gap = find
          .ancestor(
            of: find.byKey(const Key('cart-item-cart-key-1')),
            matching: find.byType(Padding),
          )
          .first;
      expect(
        tester.widget<Padding>(gap).padding.resolve(TextDirection.ltr).bottom,
        23,
      );
      final summary = find.byKey(
        const Key('cart-summary-expanded'),
        skipOffstage: false,
      );
      await tester.ensureVisible(summary);
      await tester.pumpAndSettle();
      expect(tester.widget<ExpansionTile>(summary).initiallyExpanded, isTrue);
      await tester.ensureVisible(find.byKey(const Key('coupon-field')));
      await tester.enterText(
        find.byKey(const Key('coupon-field')),
        'NOT-SUBMITTED',
      );
      publication.value = AppUiControls.fromJson({
        'cart_layout': 'compact',
        'cart_coupon_display': 'expanded',
        'cart_item_image_radius': 12,
      });
      await tester.pumpAndSettle();
      expect(find.text('NOT-SUBMITTED'), findsOneWidget);
      expect(repository.getCalls, gets);
      expect(repository.updatedQuantities, isEmpty);
      expect(repository.appliedCoupons, isEmpty);
      publication.value = AppUiControls.defaults;
      await tester.pumpAndSettle();
      expect(find.text('Bag (1)'), findsNothing);
      final itemImage = find.byType(AppNetworkImageError);
      await tester.scrollUntilVisible(
        itemImage,
        -140,
        scrollable: _cartBodyScrollable(),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(itemImage), const Size(96, 96));
      final couponDraft = find.text('NOT-SUBMITTED');
      await tester.scrollUntilVisible(
        couponDraft,
        140,
        scrollable: _cartBodyScrollable(),
      );
      await tester.pumpAndSettle();
      expect(couponDraft, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'maximum remote cart sizes fit narrow RTL and keep quantity and checkout usable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final publication = ValueNotifier(
        AppUiControls.fromJson({
          'cart_layout': 'compact',
          'cart_side_padding': 28,
          'cart_item_image_width': 112,
          'cart_item_image_height': 160,
          'cart_item_name_size': 20,
          'cart_item_name_lines': 3,
          'cart_checkout_button_height': 64,
          'cart_checkout_button_font_size': 22,
          'cart_checkout_button_radius': 0,
          'cart_checkout_ar': 'راجع الطلب',
        }),
      );
      addTearDown(publication.dispose);
      final repository = _WidgetCartRepository();
      var checkouts = 0;
      await _pumpCart(
        tester,
        repository,
        publication: publication,
        locale: const Locale('ar'),
        onCheckout: (_, cart) {
          checkouts++;
        },
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('راجع الطلب'), findsOneWidget);
      await tester.tap(find.byKey(const Key('increase-cart-key-1')));
      await tester.pumpAndSettle();
      expect(repository.updatedQuantities, [2]);
      await tester.tap(find.byKey(const Key('checkout-button')));
      await tester.pump();
      expect(checkouts, 1);
      expect(tester.takeException(), isNull);
      publication.value = AppUiControls.fromJson({
        ...publication.value.values,
        'cart_layout': 'classic',
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('checkout-button')).hitTestable(),
        findsOneWidget,
      );
    },
  );
  for (final language in ['en', 'ar']) {
    testWidgets(
      'shows the saving on the eligible blouse only and aligns EGP totals ($language)',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final ar = language == 'ar';
        final repository = _WidgetCartRepository(
          current: _eligibleItemCart(discounted: true),
        );
        await _pumpCart(tester, repository, locale: Locale(language));
        await tester.pumpAndSettle();

        final each = ar ? 'للقطعة' : 'each';
        expect(find.text('EGP465 $each'), findsOneWidget);
        expect(find.text('EGP225 $each'), findsOneWidget);
        expect(find.byKey(const Key('cart-saving-pj')), findsNothing);
        final blouse = find.byKey(const Key('cart-item-blouse'));
        final saving = find.descendant(
          of: blouse,
          matching: find.byKey(const Key('cart-saving-blouse')),
        );
        expect(
          tester.widget<Text>(saving).data,
          ar ? 'وفّر EGP40' : 'Save EGP40',
        );
        final regular = find.descendant(
          of: blouse,
          matching: find.text('EGP265'),
        );
        expect(
          tester.widget<Text>(regular).style?.decoration,
          TextDecoration.lineThrough,
        );
        final progress = find.byKey(const Key('rule-progress-15'));
        expect(
          find.descendant(
            of: progress,
            matching: find.text(
              ar
                  ? 'الخصم على المنتجات المشمولة فقط'
                  : 'Applied to eligible items',
            ),
          ),
          findsOneWidget,
        );
        expect(find.text('تجربة العروض'), findsNothing);

        final heading = find.text(ar ? 'ملخص الطلب' : 'Order summary');
        await tester.scrollUntilVisible(
          heading,
          140,
          scrollable: _cartBodyScrollable(),
        );
        await tester.pumpAndSettle();
        final summary = find.ancestor(of: heading, matching: find.byType(Card));
        final values = find.descendant(
          of: summary,
          matching: find.text('EGP690'),
        );
        expect(values, findsNWidgets(2));
        final delivery = find.descendant(
          of: summary,
          matching: find.text(
            ar ? 'يُحسب عند إكمال الطلب' : 'Calculated at checkout',
          ),
        );
        double trailing(Finder finder) {
          final rect = tester.getRect(finder);
          return ar ? rect.left : rect.right;
        }

        for (final value in [values.first, delivery, values.last]) {
          expect(tester.widget<Text>(value).textAlign, TextAlign.end);
          expect(trailing(value), closeTo(trailing(heading), 0.5));
        }
        expect(repository.current.totals.priceMinor, '690');
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('full-price lines have no savings or offer controls', (
    tester,
  ) async {
    await _pumpCart(
      tester,
      _WidgetCartRepository(current: _eligibleItemCart(discounted: false)),
    );
    await tester.pumpAndSettle();
    expect(find.text('EGP465 each'), findsOneWidget);
    expect(find.text('EGP265 each'), findsOneWidget);
    expect(find.byKey(const Key('cart-saving-pj')), findsNothing);
    expect(find.byKey(const Key('cart-saving-blouse')), findsNothing);
    expect(find.byKey(const Key('rule-progress-15')), findsNothing);
    expect(find.text('Applied to eligible items'), findsNothing);
    expect(find.text('تجربة العروض'), findsNothing);
    expect(find.text('EGP730'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'shows server fee discounts without subtracting from total twice',
    (tester) async {
      final json = cartJsonFixture(totalPrice: '5432');
      ((json['items'] as List<dynamic>).single
              as Map<String, dynamic>)['images'] =
          <dynamic>[];
      (json['totals'] as Map<String, dynamic>)['total_fees'] = '-600';
      final repository = _WidgetCartRepository(
        current: CartModel.fromJson(json).toEntity(),
      );
      await _pumpCart(tester, repository);
      await tester.pumpAndSettle();
      final feeDiscount = find.text('-0.600 د.ك');
      await tester.scrollUntilVisible(
        feeDiscount,
        140,
        scrollable: _cartBodyScrollable(),
      );
      await tester.pumpAndSettle();
      expect(feeDiscount, findsOneWidget);
      expect(find.text('5.432 د.ك'), findsWidgets);
      expect(repository.current.totals.priceMinor, '5432');
    },
  );
  testWidgets(
    'compact family cart preserves quantities and checkout at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _WidgetCartRepository();
      var checkoutCalls = 0;
      await _pumpCart(
        tester,
        repository,
        compact: true,
        onCheckout: (_, cart) {
          checkoutCalls++;
        },
      );
      await tester.pumpAndSettle();
      expect(find.text('Bag (1)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('increase-cart-key-1')));
      await tester.pumpAndSettle();
      expect(repository.updatedQuantities, [2]);
      await tester.tap(find.byKey(const Key('checkout-button')));
      await tester.pump();
      expect(checkoutCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('renders loading then the localized empty RTL state', (
    WidgetTester tester,
  ) async {
    final Completer<Cart> cartCompleter = Completer<Cart>();
    final _WidgetCartRepository repository = _WidgetCartRepository(
      getCompleter: cartCompleter,
    );

    await _pumpCart(tester, repository, locale: const Locale('ar'));
    expect(find.byKey(const Key('cart-loading')), findsOneWidget);

    cartCompleter.complete(_cart(empty: true));
    await tester.pumpAndSettle();
    await tester.pump();

    expect(find.text('سلتك فارغة'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.byType(CartScreen))),
      TextDirection.rtl,
    );
  });

  for (final language in ['en', 'ar']) {
    testWidgets('empty cart applies localized edits and resets in $language', (
      tester,
    ) async {
      final repository = _WidgetCartRepository(current: _cart(empty: true));
      final publication = ValueNotifier(AppUiControls.defaults);
      addTearDown(publication.dispose);
      await _pumpCart(
        tester,
        repository,
        locale: Locale(language),
        compact: true,
        publication: publication,
      );
      await tester.pumpAndSettle();
      final arabic = language == 'ar';
      final title = arabic ? 'سلة جديدة' : 'New basket';
      final message = arabic ? 'تسوّق الآن' : 'Explore the store';
      final goShopping = find.byKey(const Key('cart-go-shopping'));
      final defaultPosition = tester.getTopLeft(goShopping);
      final icon = find.byIcon(Icons.shopping_bag_outlined);
      for (final layout in ['compact', 'classic']) {
        publication.value = AppUiControls.fromJson({
          'cart_layout': layout,
          'cart_title_en': 'My basket',
          'cart_title_ar': 'سلتي',
          'cart_empty_title_en': 'New basket',
          'cart_empty_title_ar': 'سلة جديدة',
          'cart_empty_message_en': 'Explore the store',
          'cart_empty_message_ar': 'تسوّق الآن',
          'cart_empty_icon_size': 82,
          'cart_empty_top_spacing': 36,
          'cart_side_padding': 16,
        });
        await tester.pumpAndSettle();
        expect(find.text(arabic ? 'سلتي' : 'My basket'), findsOneWidget);
        expect(find.text(title), findsOneWidget);
        expect(find.text(message), findsOneWidget, reason: layout);
        expect(tester.widget<Icon>(icon).size, 82);
        expect(
          find.ancestor(
            of: find.text(message),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Padding &&
                  widget.padding ==
                      EdgeInsets.fromLTRB(
                        16,
                        36,
                        16,
                        layout == 'compact' ? 24 : 28,
                      ),
            ),
          ),
          findsOneWidget,
        );
      }
      publication.value = AppUiControls.defaults;
      await tester.pumpAndSettle();
      expect(find.text(message), findsNothing);
      expect(tester.getTopLeft(goShopping), defaultPosition);
      expect(repository.getCalls, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('shows an initial error and retries successfully', (
    WidgetTester tester,
  ) async {
    final _WidgetCartRepository repository = _WidgetCartRepository(
      remainingGetFailures: 1,
      current: _cart(empty: true),
    );
    await _pumpCart(tester, repository);
    await tester.pumpAndSettle();
    await tester.pump();

    expect(find.text('The store could not load your cart.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cart-retry-button')));
    await tester.pumpAndSettle();
    await tester.pump();

    expect(find.text('Your cart is empty'), findsOneWidget);
    expect(repository.getCalls, 2);
  });

  testWidgets('updates quantity and confirms removal before deleting', (
    WidgetTester tester,
  ) async {
    final _WidgetCartRepository repository = _WidgetCartRepository();
    await _pumpCart(tester, repository);
    await tester.pumpAndSettle();
    await tester.pump();

    expect(find.text('Test product'), findsOneWidget);
    expect(find.text('1.530 د.ك'), findsOneWidget);

    await tester.tap(find.byKey(const Key('increase-cart-key-1')));
    await tester.pumpAndSettle();
    expect(repository.updatedQuantities, <int>[2]);
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('remove-cart-key-1')));
    await tester.pumpAndSettle();
    expect(find.text('Remove this item?'), findsOneWidget);
    expect(repository.removeCalls, isEmpty);

    await tester.tap(find.byKey(const Key('confirm-remove-button')));
    await tester.pumpAndSettle();
    expect(repository.removeCalls, <String>['cart-key-1']);
    expect(find.text('Your cart is empty'), findsOneWidget);
  });

  testWidgets('applies a coupon and delegates checkout to the shell', (
    WidgetTester tester,
  ) async {
    final _WidgetCartRepository repository = _WidgetCartRepository();
    int checkoutCalls = 0;
    await _pumpCart(
      tester,
      repository,
      onCheckout: (BuildContext context, Cart cart) {
        checkoutCalls++;
      },
    );
    await tester.pumpAndSettle();
    await tester.pump();

    final couponField = find.byKey(const Key('coupon-field'));
    await tester.scrollUntilVisible(
      couponField,
      140,
      scrollable: _cartBodyScrollable(),
    );
    await tester.enterText(couponField, 'WELCOME');
    await tester.pumpAndSettle();
    final applyCoupon = find.byKey(
      const Key('apply-coupon-button'),
      skipOffstage: false,
    );
    await Scrollable.ensureVisible(tester.element(applyCoupon), alignment: 0.5);
    await tester.pumpAndSettle();
    expect(applyCoupon.hitTestable(), findsOneWidget);
    await tester.tap(applyCoupon);
    await tester.pumpAndSettle();
    expect(repository.appliedCoupons, <String>['WELCOME']);
    final appliedCoupon = find.byKey(const Key('coupon-WELCOME'));
    await tester.scrollUntilVisible(
      appliedCoupon,
      140,
      scrollable: _cartBodyScrollable(),
    );
    await tester.pumpAndSettle();
    expect(appliedCoupon, findsOneWidget);

    final checkout = find.byKey(const Key('checkout-button'));
    expect(checkout.hitTestable(), findsOneWidget);
    await tester.tap(checkout);
    await tester.pump();
    expect(checkoutCalls, 1);
  });
}

Finder _cartBodyScrollable() => find
    .descendant(
      of: find.byKey(const Key('cart-items-scroll-view')),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _pumpCart(
  WidgetTester tester,
  CartRepository repository, {
  Locale locale = const Locale('en'),
  CartCheckoutCallback? onCheckout,
  bool compact = false,
  ValueNotifier<AppUiControls>? publication,
}) {
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        cartRepositoryProvider.overrideWithValue(repository),
        compactFamilyProvider.overrideWithValue(compact),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(useMaterial3: true),
        home: publication == null
            ? CartScreen(onCheckout: onCheckout)
            : ValueListenableBuilder<AppUiControls>(
                valueListenable: publication,
                child: CartScreen(onCheckout: onCheckout),
                builder: (_, controls, child) =>
                    AppUiControlsScope(controls: controls, child: child!),
              ),
      ),
    ),
  );
}

class _WidgetCartRepository implements CartRepository {
  _WidgetCartRepository({
    this.getCompleter,
    this.remainingGetFailures = 0,
    Cart? current,
  }) : current = current ?? _cart();

  final Completer<Cart>? getCompleter;
  int remainingGetFailures;
  Cart current;
  int getCalls = 0;
  final List<int> updatedQuantities = <int>[];
  final List<String> removeCalls = <String>[];
  final List<String> appliedCoupons = <String>[];

  @override
  Future<Cart> getCart() async {
    getCalls++;
    if (remainingGetFailures > 0) {
      remainingGetFailures--;
      throw const CartRepositoryException(
        kind: CartFailureKind.connection,
        message: 'Offline',
      );
    }
    if (getCompleter != null) {
      return getCompleter!.future;
    }
    return current;
  }

  @override
  Future<Cart> addItem({
    required int productId,
    int quantity = 1,
    List<CartItemVariation> variation = const <CartItemVariation>[],
  }) async {
    return current;
  }

  @override
  Future<Cart> updateItem({required String key, required int quantity}) async {
    updatedQuantities.add(quantity);
    current = _cart(quantity: quantity);
    return current;
  }

  @override
  Future<Cart> removeItem(String key) async {
    removeCalls.add(key);
    current = _cart(empty: true);
    return current;
  }

  @override
  Future<Cart> applyCoupon(String code) async {
    appliedCoupons.add(code);
    current = _cart(couponCode: code);
    return current;
  }

  @override
  Future<Cart> removeCoupon(String code) async {
    current = _cart(includeCoupon: false);
    return current;
  }
}

Map<String, Object> _notice(
  String id, {
  String status = 'eligible',
  Map<String, Object> display = const {'show_popup': true},
}) => {
  'id': id,
  'title': id,
  'kind': 'quantity',
  'current': 1,
  'target': 2,
  'status': status,
  'code': 'SEASON',
  'display': display,
};

Cart _popupCart(List<Map<String, Object>> offers) {
  final json = cartJsonFixture();
  json['items'][0]['images'] = [];
  json['coupons'] = [];
  json['extensions'] = {
    'woomobile': {'offers': offers},
  };
  return CartModel.fromJson(json).toEntity();
}

class _OfferRepository extends _WidgetCartRepository {
  _OfferRepository() : super(current: _response(1));

  bool reject = false;
  final removed = <String>[];

  static Cart _response(int quantity, {bool applied = false}) {
    final json = cartJsonFixture(itemsCount: quantity);
    json['items'][0]['quantity'] = quantity;
    json['items'][0]['images'] = [];
    json['coupons'][0]['code'] = 'season';
    if (!applied) json['coupons'] = [];
    json['extensions'] = {
      'woomobile': {
        'offers': [
          {
            'id': 'season',
            'title': 'Season offer',
            'kind': 'quantity',
            'current': quantity,
            'target': 2,
            'status': applied
                ? 'applied'
                : quantity == 2
                ? 'eligible'
                : 'progress',
            'code': 'SEASON',
            'display': {'show_apply': true, 'show_code': false},
          },
        ],
      },
    };
    return CartModel.fromJson(json).toEntity();
  }

  @override
  Future<Cart> updateItem({required String key, required int quantity}) async =>
      current = _response(quantity);

  @override
  Future<Cart> applyCoupon(String code) async {
    appliedCoupons.add(code);
    if (reject) {
      throw const CartRepositoryException(
        kind: CartFailureKind.invalidInput,
        message: 'Coupon expired',
      );
    }
    return current = _response(2, applied: true);
  }

  @override
  Future<Cart> removeCoupon(String code) async {
    removed.add(code);
    return current = _response(2);
  }
}

Cart _eligibleItemCart({required bool discounted}) {
  final blouse = discounted ? '225' : '265';
  final total = discounted ? '690' : '730';
  final json = cartJsonFixture(totalPrice: total, itemsCount: 2);
  const currency = {
    'currency_code': 'EGP',
    'currency_symbol': 'EGP',
    'currency_minor_unit': 0,
    'currency_decimal_separator': '.',
    'currency_thousand_separator': ',',
    'currency_prefix': 'EGP',
    'currency_suffix': '',
  };
  final base = (json['items'] as List<dynamic>).single as Map<String, dynamic>;
  Map<String, dynamic> line(
    int id,
    String key,
    String name,
    String price,
    String regular,
  ) => {
    ...base,
    'id': id,
    'key': key,
    'name': name,
    'sku': key,
    'images': <dynamic>[],
    'variation': <dynamic>[],
    'low_stock_remaining': null,
    'prices': <String, dynamic>{
      ...currency,
      'price': price,
      'regular_price': regular,
      'sale_price': price,
    },
    'totals': <String, dynamic>{
      ...currency,
      'line_subtotal': price,
      'line_total': price,
      'line_subtotal_tax': '0',
      'line_total_tax': '0',
    },
  };
  json['items'] = [
    line(38, 'pj', 'Butterfly pajamas', '465', '465'),
    line(39, 'blouse', 'Blouse', blouse, '265'),
  ];
  json['coupons'] = <dynamic>[];
  json['totals'] = <String, dynamic>{
    ...currency,
    'total_items': total,
    'total_items_tax': '0',
    'total_fees': '0',
    'total_fees_tax': '0',
    'total_discount': '0',
    'total_discount_tax': '0',
    'total_shipping': '0',
    'total_shipping_tax': '0',
    'total_tax': '0',
    'total_price': total,
  };
  if (discounted) {
    json['extensions'] = {
      'woomobile': {
        'rule_progress': [
          {
            'id': 15,
            'metric': 'qty',
            'current': 1,
            'goal': 1,
            'remaining': 0,
            'percent': 100,
            'earned': true,
            'reward': '15%',
            'currency': 'EGP',
            'use_brand': true,
          },
        ],
      },
    };
  }
  return CartModel.fromJson(json).toEntity();
}

Cart _cart({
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
