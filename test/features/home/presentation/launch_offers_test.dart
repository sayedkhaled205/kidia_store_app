import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/core/app_design/application_identity_provider58.dart';
import 'package:mobishop_store_app/features/cart/data/models/cart_model.dart';
import 'package:mobishop_store_app/features/cart/presentation/controllers/cart_controller.dart';
import 'package:mobishop_store_app/shared/widgets/common/store_offers.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_item.dart';
import 'package:mobishop_store_app/features/cart/domain/repositories/cart_repository.dart';
import 'package:mobishop_store_app/features/cart/presentation/adapters/product_purchase_selection.dart';
import 'package:mobishop_store_app/features/cart/presentation/cart_screen.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_providers.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_layout.dart';
import 'package:mobishop_store_app/features/home/presentation/pages/home_page.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/compact_family_provider.dart';
import '../../cart/data/cart_test_fixture.dart';

const coupon = {
  'id': 'wc-18',
  'title': 'Save 10%',
  'title_ar': 'خصم ١٠٪',
  'description': '10% off · Min. spend 200 EGP · Selected products only',
  'description_ar':
      'خصم 10% · الحد الأدنى للسلة 200 EGP · على منتجات محددة فقط',
  'code': 'artwork10',
  'kind': 'none',
  'status': 'eligible',
  'display': {'show_popup': true, 'show_code': true, 'show_apply': true},
};
const rule = {
  'id': 'wdr-1',
  'source': 'rule',
  'title': '15% on 3 items',
  'title_ar': 'خصم ١٥٪ على ٣ قطع',
  'status': 'eligible',
  'kind': 'none',
  'code': 'HIDDEN',
  'display': {'show_popup': true, 'show_code': true, 'show_apply': true},
};

Cart response({Object? launch = const [coupon, rule], bool empty = true}) {
  final raw = cartJsonFixture(itemsCount: empty ? 0 : 1);
  raw['coupons'] = [];
  raw['items'][0]['images'] = [];
  if (empty) raw['items'] = [];
  raw['extensions'] = {
    'woomobile': {
      'offers': empty ? [] : [coupon],
      'launch_offers': ?launch,
    },
  };
  return CartModel.fromJson(raw).toEntity();
}

class _Store implements CartRepository {
  _Store(this.current);
  Cart current;
  Completer<Cart>? pending;
  int reads = 0;
  final applied = <String>[];
  @override
  Future<Cart> getCart() async {
    reads++;
    return pending == null ? current : await pending!.future;
  }

  @override
  Future<Cart> addItem({
    required int productId,
    int quantity = 1,
    List<CartItemVariation> variation = const [],
  }) async => current = response(empty: false, launch: null);
  @override
  Future<Cart> applyCoupon(String code) async {
    applied.add(code);
    return current;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, Object> _campaign({
  String placement = 'popup',
  String revision = 'a',
  int delay = 0,
  int seconds = 0,
  String end = '',
}) => {
  ...coupon,
  'reward_type': 'percent',
  'reward_value': '10',
  'display': {
    'placement': placement,
    'claim_coupon': true,
    'show_code': true,
    'show_popup': true,
    'template_id': 8,
    'template_revision': revision * 64,
    'popup_delay': delay,
    'popup_seconds': seconds,
    'campaign_end': end,
    'canvas': true,
    'description': 'This weekend only',
    'style': 'midnight',
    'terms': 'Min. spend 200 EGP · Selected products only',
    'layers': [
      {'role': 'tag', 'x': 50, 'y': 14},
      {'role': 'reward', 'x': 50, 'y': 30, 'size': 32},
      {'role': 'title', 'x': 50, 'y': 50},
      {'role': 'description', 'x': 50, 'y': 65},
      {'text': 'Weekend', 'text_ar': 'نهاية الأسبوع', 'x': 50, 'y': 82},
    ],
  },
};

Cart _claimCart({
  bool empty = false,
  bool applied = false,
  String status = 'eligible',
  String revision = 'a',
  String placement = 'popup',
  int seconds = 0,
  int delay = 0,
}) {
  final raw = cartJsonFixture(itemsCount: empty ? 0 : 1);
  raw['items'][0]['images'] = [];
  if (empty) raw['items'] = [];
  if (applied) {
    raw['coupons'][0]['code'] = 'artwork10';
  } else {
    raw['coupons'] = [];
  }
  final offer = _campaign(placement: placement, delay: delay, seconds: seconds);
  raw['extensions'] = {
    'woomobile': {
      'launch_offers': [if (placement == 'popup') offer],
      'offers': [if (placement != 'popup') offer],
      'claimable_offers': [
        {
          ..._campaign(revision: revision, placement: placement),
          'status': status,
        },
      ],
    },
  };
  return CartModel.fromJson(raw).toEntity();
}

class _Claims extends _Store {
  _Claims(super.current);
  bool accept = true;
  String onAdd = 'eligible';
  @override
  Future<Cart> applyCoupon(String code) async {
    applied.add(code);
    if (accept) current = _claimCart(applied: true);
    return current;
  }

  @override
  Future<Cart> addItem({
    required int productId,
    int quantity = 1,
    List<CartItemVariation> variation = const [],
  }) async => current = _claimCart(status: onAdd);
  @override
  Future<Cart> removeCoupon(String code) async => current = _claimCart();
}

final layout = HomeLayout(
  version: 1,
  page: 'home',
  locale: 'en',
  updatedAt: DateTime(2026),
  blocks: const [
    PromoStripBlock(
      id: 'promo',
      enabled: true,
      text: 'Welcome home',
      backgroundColor: '#FFFFFF',
      textColor: '#111111',
      action: HomeAction(type: 'cart', value: ''),
    ),
  ],
);

Future<(ProviderContainer, GoRouter)> _mount(
  WidgetTester tester,
  _Store store, {
  bool ar = false,
  String start = '/',
  Future<HomeLayout>? ready,
  bool indexed = false,
}) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      applicationIdentity58Provider.overrideWithValue(null),
      cartRepositoryProvider.overrideWithValue(store),
      compactFamilyProvider.overrideWithValue(false),
      cmsPageLayoutProvider.overrideWith(
        (ref, page) async => CmsPageLayout.fallback(page),
      ),
      homeLayoutProvider.overrideWith(
        (ref, locale) async => ready == null ? layout : await ready,
      ),
    ],
  );
  final pages = <GoRoute>[
    GoRoute(
      path: '/',
      builder: (_, _) => const HomePage(),
      routes: [
        GoRoute(
          path: 'product',
          builder: (_, _) => const Scaffold(body: Text('Product')),
        ),
        GoRoute(path: 'cart', builder: (_, _) => const CartScreen()),
      ],
    ),
    GoRoute(
      path: '/other',
      builder: (_, _) => const Scaffold(body: Text('Other')),
    ),
  ];
  final router = GoRouter(
    initialLocation: start,
    routes: indexed
        ? [
            StatefulShellRoute.indexedStack(
              builder: (_, _, shell) => shell,
              branches: [
                for (final page in pages) StatefulShellBranch(routes: [page]),
              ],
            ),
          ]
        : pages,
  );
  addTearDown(() {
    router.dispose();
    container.dispose();
  });
  // The production header can already have started the cart read.
  container.read(cartBadgeCountProvider);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: router,
        locale: Locale(ar ? 'ar' : 'en'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return (container, router);
}

void main() {
  final launch = find.byKey(const Key('launch-offer-popup'));
  final cartDialog = find.byKey(const Key('cart-offer-popup'));
  final claimButton = find.byKey(const Key('claim-coupon-wc-18'));

  testWidgets('dismissal cancels queued attempts even after qualification', (
    tester,
  ) async {
    final store = _Claims(_claimCart(empty: true, status: 'progress'));
    final (container, router) = await _mount(tester, store);
    await tester.pumpAndSettle();
    final controller = container.read(cartControllerProvider.notifier);
    final offer = store.current.launchOffers!.single;
    expect(await controller.claimCoupon(offer), CouponClaimState.queued);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    router.go('/cart');
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved for this session'), findsOneWidget);
    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pumpAndSettle();
    await controller.addSelection(ProductPurchaseSelection(productId: 38));
    await controller.refreshCart();
    expect(store.applied, isEmpty);
  });

  test('claims require public, versioned manual coupons and valid timers', () {
    final row = _campaign(delay: 500, seconds: 800);
    final parsed = response(launch: [row]).launchOffers!.single;
    expect(parsed.popupSeconds, 300);
    expect(parsed.popupDelay, 60);
    expect(parsed.claim, isNotNull);
    for (final changed in [
      {...row, 'code': 'wmauto-secret'},
      {...row, 'source': 'rule'},
      {
        ...row,
        'display': {...row['display']! as Map, 'show_code': false},
      },
      {
        ...row,
        'display': {...row['display']! as Map, 'template_revision': 'invalid'},
      },
    ]) {
      expect(response(launch: [changed]).launchOffers!.single.claim, isNull);
    }
  });

  testWidgets(
    'Home canvas shows only positioned roles, waits then closes its own dialog',
    (tester) async {
      await _mount(tester, _Claims(_claimCart(delay: 2, seconds: 3)));
      await tester.pumpAndSettle();
      expect(launch, findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(launch, findsOneWidget);
      for (final text in [
        'STORE OFFER',
        'This weekend only',
        'Save 10%',
        '10% off',
        'Weekend',
        'Min. spend 200 EGP · Selected products only',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      final rect = tester.getRect(find.byKey(const Key('offer-layer-frame')));
      final frame = rect.size;
      final art = tester.getRect(find.byKey(const Key('offer-canvas-art')));
      expect(art.width, closeTo(frame.width * .26, .01));
      expect(art.center.dx, closeTo(rect.center.dx, .01));
      expect(art.center.dy, closeTo(rect.top + frame.height * .18, .01));
      expect(frame.width, frame.height);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(launch, findsNothing);
      expect(find.text('Welcome home'), findsOneWidget);
    },
  );

  testWidgets('delayed popup cannot cover product after navigation', (
    tester,
  ) async {
    final (_, router) = await _mount(tester, _Claims(_claimCart(delay: 2)));
    router.go('/product');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(launch, findsNothing);
    expect(find.text('Product'), findsOneWidget);
  });

  testWidgets(
    'empty Home queue waits for cart qualification and never reapplies after removal',
    (tester) async {
      final store = _Claims(_claimCart(empty: true, status: 'progress'))
        ..onAdd = 'progress';
      final (container, router) = await _mount(tester, store);
      await tester.pumpAndSettle();
      await tester.ensureVisible(claimButton);
      await tester.tap(claimButton);
      await tester.pumpAndSettle();
      expect(find.textContaining('Saved for this session'), findsOneWidget);
      expect(store.applied, isEmpty);
      expect(router.routerDelegate.currentConfiguration.uri.path, '/');
      final controller = container.read(cartControllerProvider.notifier);
      await controller.addSelection(ProductPurchaseSelection(productId: 38));
      await tester.pumpAndSettle();
      expect(store.applied, isEmpty);
      store.onAdd = 'eligible';
      await controller.addSelection(ProductPurchaseSelection(productId: 38));
      await tester.pumpAndSettle();
      expect(store.applied, ['artwork10']);
      expect(find.text('Coupon applied'), findsOneWidget);
      await controller.removeCoupon('artwork10');
      await controller.refreshCart();
      await tester.pumpAndSettle();
      expect(store.applied, ['artwork10']);
      expect(controller.claimState('artwork10'), isNull);
    },
  );

  testWidgets(
    'Arabic confirmation on Home needs a matching Woo coupon and stays on Home',
    (tester) async {
      final store = _Claims(_claimCart());
      final (_, router) = await _mount(tester, store, ar: true);
      await tester.pumpAndSettle();
      await tester.ensureVisible(claimButton);
      await tester.tap(claimButton);
      await tester.pumpAndSettle();
      expect(find.text('تم تطبيق الكوبون'), findsOneWidget);
      expect(store.applied, ['artwork10']);
      expect(router.routerDelegate.currentConfiguration.uri.path, '/');
    },
  );

  testWidgets(
    'stale, expired or unavailable campaigns cannot mutate checkout',
    (tester) async {
      final store = _Claims(_claimCart(revision: 'b'));
      final (container, _) = await _mount(tester, store);
      await tester.pumpAndSettle();
      final controller = container.read(cartControllerProvider.notifier);
      final offer = store.current.launchOffers!.single;
      expect(await controller.claimCoupon(offer), CouponClaimState.failed);
      store.current = _claimCart(status: 'unavailable');
      expect(await controller.claimCoupon(offer), CouponClaimState.failed);
      final expired = response(
        launch: [_campaign(end: '2000-01-01T00:00:00Z')],
      ).launchOffers!.single;
      expect(await controller.claimCoupon(expired), CouponClaimState.failed);
      expect(store.applied, isEmpty);
      store.current = _claimCart();
      store.accept = false;
      expect(await controller.claimCoupon(offer), CouponClaimState.failed);
      await controller.refreshCart();
      expect(store.applied, ['artwork10']);
    },
  );

  for (final placement in ['product', 'cart']) {
    testWidgets('claim on $placement banner only submits once', (tester) async {
      final store = _Claims(_claimCart(placement: placement));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [cartRepositoryProvider.overrideWithValue(store)],
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 360,
                child: StoreOffers(
                  cart: placement == 'cart' ? store.current : null,
                  offers: store.current.offers,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final area = tester.getSize(find.byKey(const Key('offer-layer-frame')));
      expect(area.height, area.width * .4);
      await tester.tap(claimButton);
      await tester.pumpAndSettle();
      expect(store.applied, ['artwork10']);
      expect(find.text('Coupon applied'), findsOneWidget);
    });
  }

  test('parse only opted-in notices, separate from regular cart data', () {
    final value = response(
      launch: [
        coupon,
        rule,
        coupon,
        null,
        'bad',
        {
          ...coupon,
          'id': 'hidden',
          'display': {'show_popup': false},
        },
        {
          ...coupon,
          'id': 'bad-flag',
          'display': {'show_popup': 'true'},
        },
        {...coupon, 'id': 'applied', 'status': 'applied'},
        {
          ...coupon,
          'id': 'progress',
          'status': 'progress',
          'current': 1,
          'kind': 'quantity',
          'target': 3,
        },
      ],
    );
    expect(value.launchOffers!.map((o) => o.id), ['wc-18', 'wdr-1']);
    expect(value.launchOffers!.last.code, isEmpty);
    expect(value.offers, isEmpty);
    expect(response(launch: []).launchOffers, isEmpty);
    expect(response(launch: 'bad').launchOffers, isNull);
    expect(response(launch: null).launchOffers, isNull);
  });

  testWidgets(
    'empty cart on Home shows one read-only announcement, no duplicate after adding or revisiting',
    (tester) async {
      final store = _Store(response());
      final (container, router) = await _mount(tester, store);
      await tester.pumpAndSettle();
      expect(store.reads, 1);
      expect(launch, findsOneWidget);
      expect(find.text('Save 10%'), findsOneWidget);
      expect(find.textContaining('Min. spend 200 EGP'), findsOneWidget);
      expect(find.text('15% on 3 items'), findsOneWidget);
      expect(find.text('artwork10'), findsOneWidget);
      expect(find.text('HIDDEN'), findsNothing);
      expect(find.text('Apply offer'), findsNothing);
      expect(find.text('Offer applied'), findsNothing);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(store.applied, isEmpty);
      final controller = container.read(cartControllerProvider.notifier);
      await controller.addSelection(ProductPurchaseSelection(productId: 38));
      await tester.pumpAndSettle();
      expect(controller.supportsLaunchOffers, isTrue);
      router.go('/cart');
      await tester.pumpAndSettle();
      expect(cartDialog, findsNothing);
      expect(launch, findsNothing);
      expect(find.text('Apply offer'), findsOneWidget);
      await tester.ensureVisible(find.text('Apply offer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply offer'));
      await tester.pumpAndSettle();
      expect(store.applied, ['artwork10']);
      store.current = response();
      router.go('/other');
      await tester.pumpAndSettle();
      await controller.refreshCart();
      router.go('/');
      await tester.pumpAndSettle();
      expect(launch, findsNothing);
      expect(find.text('Welcome home'), findsOneWidget);
    },
  );

  testWidgets('waits for Home then presents terms in a narrow RTL viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 470);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ready = Completer<HomeLayout>();
    await _mount(tester, _Store(response()), ar: true, ready: ready.future);
    expect(launch, findsNothing);
    ready.complete(layout);
    await tester.pumpAndSettle();
    expect(launch, findsOneWidget);
    expect(find.text('عروض المتجر'), findsNothing);
    expect(find.textContaining('لكل عرض شروطه'), findsNothing);
    expect(find.textContaining('على منتجات محددة فقط'), findsOneWidget);
    await tester.ensureVisible(find.text('خصم ١٥٪ على ٣ قطع'));
    await tester.pumpAndSettle();
    expect(find.text('تطبيق العرض'), findsNothing);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(launch, findsNothing);
  });

  for (final visible in <bool?>[null, true, false]) {
    testWidgets('countdown $visible keeps the actual expiry', (tester) async {
      final end = DateTime.now().toUtc().add(const Duration(hours: 3));
      final offer = _campaign(end: end.toIso8601String());
      final settings = offer['display'] as Map;
      if (visible != null) settings['show_countdown'] = visible;
      final cart = response(launch: [offer]);
      final item = cart.launchOffers!.single;
      expect(item.showCountdown, visible != false);
      expect(item.activeAt(end), isFalse);
      expect(item.activeAt(end.subtract(const Duration(seconds: 1))), isTrue);
      await _mount(tester, _Store(cart));
      await tester.pumpAndSettle();
      expect(launch, findsOneWidget);
      expect(
        find.text('Ends in'),
        visible == false ? findsNothing : findsOneWidget,
      );
      expect(find.textContaining('Selected products only'), findsOneWidget);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('standalone launch popup without discount or coupon', (
    tester,
  ) async {
    final message = <String, dynamic>{
      'id': 'announcement-test',
      'source': 'announcement',
      'title': 'Spring is here',
      'description': 'Browse the new collection',
      'status': 'eligible',
      'kind': 'none',
      'display': {'show_popup': true, 'popup_seconds': 4},
      'announcement': {
        'cta': 'Shop now',
        'url': 'https://example.org/shop',
        'mobile_width': 75,
        'radius': 16,
        'overlay': 45,
      },
    };
    final cart = response(launch: [message]);
    expect(cart.launchOffers!.single.announcement!.width, 75);
    await _mount(tester, _Store(cart));
    await tester.pumpAndSettle();
    expect(find.text('Spring is here'), findsOneWidget);
    expect(find.text('Shop now'), findsOneWidget);
    expect(find.text('Browse the new collection'), findsOneWidget);
    expect(find.text('STORE OFFER'), findsNothing);
    expect(find.byType(CloseButton), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(launch, findsNothing);
  });

  testWidgets('one launch card without a second title or wrapper', (
    tester,
  ) async {
    final offer = {
      ...rule,
      'title': 'Special offer',
      'display': {
        'canvas': true,
        'placement': 'popup',
        'show_popup': true,
        'layers': [
          for (final role in ['title', 'reward'])
            {
              'role': role,
              'x': 50,
              'y': role == 'title' ? 70 : 45,
              'size': 16,
              'bold': true,
              'color': '#ffffff',
              'text': '',
              'text_ar': '',
            },
        ],
      },
    };
    await _mount(tester, _Store(response(launch: [offer])));
    await tester.pumpAndSettle();
    expect(launch, findsOneWidget);
    expect(find.text('Store offers'), findsNothing);
    expect(find.textContaining('Each offer has its own terms'), findsNothing);
    expect(find.text('Special offer'), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(launch, findsNothing);
  });

  testWidgets('slow response cannot interrupt navigation or open on return', (
    tester,
  ) async {
    final store = _Store(response())..pending = Completer<Cart>();
    final (_, router) = await _mount(tester, store);
    expect(find.text('Welcome home'), findsOneWidget);
    router.go('/product');
    await tester.pumpAndSettle();
    store.pending!.complete(store.current);
    await tester.pumpAndSettle();
    expect(find.text('Product'), findsOneWidget);
    expect(launch, findsNothing);
    router.go('/');
    await tester.pumpAndSettle();
    expect(launch, findsNothing);
  });

  testWidgets(
    'opening an external product link leaves that destination clear',
    (tester) async {
      await _mount(tester, _Store(response()), start: '/product');
      await tester.pumpAndSettle();
      expect(find.text('Product'), findsOneWidget);
      expect(launch, findsNothing);
    },
  );

  testWidgets('new connector with no campaigns does not show a cart popup', (
    tester,
  ) async {
    final (_, router) = await _mount(
      tester,
      _Store(response(empty: false, launch: [])),
    );
    await tester.pumpAndSettle();
    expect(launch, findsNothing);
    router.go('/cart');
    await tester.pumpAndSettle();
    expect(cartDialog, findsNothing);
    expect(find.text('Apply offer'), findsOneWidget);
  });

  testWidgets('old connector still offers the legacy popup only in the cart', (
    tester,
  ) async {
    final (_, router) = await _mount(
      tester,
      _Store(response(empty: false, launch: null)),
    );
    await tester.pumpAndSettle();
    expect(launch, findsNothing);
    router.go('/cart');
    await tester.pumpAndSettle();
    expect(cartDialog, findsOneWidget);
  });

  testWidgets(
    'waits for the initial permission sheet without repeating on resume',
    (tester) async {
      final store = _Store(response())..pending = Completer<Cart>();
      await _mount(tester, store, indexed: true);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      store.pending!.complete(store.current);
      await tester.pump();
      expect(launch, findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(launch, findsOneWidget);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(launch, findsNothing);
      expect(store.reads, 1);
    },
  );

  testWidgets('a hidden Home tab cannot present on top of a second tab', (
    tester,
  ) async {
    final store = _Store(response())..pending = Completer<Cart>();
    final (_, router) = await _mount(tester, store, indexed: true);
    router.go('/other');
    await tester.pumpAndSettle();
    store.pending!.complete(store.current);
    await tester.pumpAndSettle();
    expect(find.text('Other'), findsOneWidget);
    expect(launch, findsNothing);
    router.go('/');
    await tester.pumpAndSettle();
    expect(launch, findsNothing);
  });

  testWidgets('does not announce an expired coupon', (tester) async {
    final old = {...coupon, 'ends_at': '2000-01-01T00:00:00Z'};
    await _mount(tester, _Store(response(launch: [old])));
    await tester.pumpAndSettle();
    expect(launch, findsNothing);
  });

  testWidgets('failed cart read leaves Home available without a retry', (
    tester,
  ) async {
    final store = _Store(response())..pending = Completer<Cart>();
    await _mount(tester, store);
    store.pending!.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(launch, findsNothing);
    expect(find.text('Welcome home'), findsOneWidget);
    expect(store.reads, 1);
  });
}
