import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/cms_page_chrome.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';

void main() {
  testWidgets('compact search handles a zero-width surface on startup', (
    WidgetTester tester,
  ) async {
    final base = _layout(page: 'home', transition: 'smooth_compact');
    const search = {
      'rows': [
        {
          'columns': [
            {'width': 100, 'align': 'center', 'items': ['search_bar']},
          ],
        },
      ],
    };
    final layout = CmsPageLayout(
      page: base.page,
      header: CmsPageComponent(
        id: 'header',
        type: 'app_header',
        enabled: true,
        settings: {
          ...base.header.settings,
          'layout_json': search,
          'compact_layout_json': search,
        },
      ),
      elements: base.elements,
      footer: base.footer,
    );
    for (final width in [0.0, 390.0, 0.0, 360.0]) {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Center(
              child: SizedBox(
                width: width,
                child: CmsPageAppBar(layout: layout, defaultTitle: 'Home'),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('cms-page-morphing-search')),
        width > 0 ? findsOneWidget : findsNothing,
      );
    }
  });

  testWidgets('persistent header actions stay fixed throughout repeated scrolling', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final rtl in [false, true]) {
      for (final actionType in ['cart', 'orders']) {
        final controller = ScrollController();
        var presses = 0;
        final base = _layout(page: 'home', transition: 'smooth_compact', height: 112);
        final layout = CmsPageLayout(
          page: base.page,
          header: CmsPageComponent(
            id: 'header', type: 'app_header', enabled: true,
            settings: {
              ...base.header.settings,
              'horizontal_padding': 16,
              'compact_horizontal_padding': rtl ? 24 : 16,
              'compact_side_margin': rtl ? 8 : 0,
              'logo_text': 'Store',
              'layout_json': {'rows': [
                {'columns': [
                  {'width': 80, 'align': 'left', 'items': ['logo']},
                  {'width': 20, 'align': 'right', 'items': [actionType]},
                ]},
                {'columns': [{'width': 100, 'align': 'left', 'items': ['search_bar']}]},
              ]},
            },
          ),
          elements: base.elements,
          footer: base.footer,
        );
        await _pumpPage(tester, layout: layout, rtl: rtl,
          scrollController: controller, actions: [
            CmsPageHeaderAction(type: actionType,
              icon: Icons.shopping_bag_outlined, tooltip: 'Fixed action',
              onPressed: () => presses++),
          ]);
        final action = find.byTooltip('Fixed action');
        final initialRect = tester.getRect(action);
        final search = find.byKey(const Key('cms-page-morphing-search'));
        final initialSearchTop = tester.getTopLeft(search).dy;
        for (final offset in <double>[1, 8, 24, 32, 40, 56, 64, 160, 48, 12, 0, 64, 0]) {
          controller.jumpTo(offset);
          await tester.pump();
          expect(tester.getRect(action), initialRect,
            reason: '$actionType rtl=$rtl scroll=$offset');
          if (offset >= 64) {
            expect(tester.getTopLeft(search).dy, lessThan(initialSearchTop));
            await tester.tap(action);
            presses--;
            expect(presses, 0);
          }
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
    }
  });

  testWidgets('short wordmark uses its saved contain frame without stretching', (tester) async {
    for (final fit in ['contain', 'cover']) {
      final base = _layout(page: 'home', height: 112);
      final layout = CmsPageLayout(page: base.page, header: CmsPageComponent(
        id: 'header', type: 'app_header', enabled: true, settings: {
          ...base.header.settings,
          'logo_url': 'https://store.example/logo.png',
          'logo_width': 100, 'logo_height': 32, 'logo_fit': fit,
          'layout_json': {'rows': [
            {'columns': [{'width': 100, 'align': 'left', 'items': ['logo']}]},
          ]},
        }), elements: base.elements, footer: base.footer);
      await _pumpPage(tester, layout: layout);
      final image = tester.widget<AppNetworkImage>(find.byType(AppNetworkImage));
      expect(image.width, 100);
      expect(image.height, 32);
      expect(image.fit, fit == 'contain' ? BoxFit.contain : BoxFit.cover);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('pill compact shape survives serialized zero radius and keeps custom radius', (tester) async {
    for (final entry in <(String, double, double, double)>[
      ('pill', 60, 0, 30), ('pill', 80, 0, 40),
      ('pill', 80, 12, 12), ('standard', 80, 0, 0),
    ]) {
      final base = _layout(compactHeight: entry.$2, transition: 'instant');
      final layout = CmsPageLayout(
        page: base.page, elements: base.elements, footer: base.footer,
        header: CmsPageComponent(id: base.header.id, type: base.header.type,
          enabled: true, settings: {...base.header.settings,
            'compact_style': entry.$1, 'compact_radius': entry.$3}),
      );
      await _pumpPage(tester, layout: layout);
      await tester.drag(find.byKey(const Key('cms-page-scroll')), const Offset(0, -240));
      await tester.pumpAndSettle();
      expect(_appBar(tester).compact, isTrue);
      final material = tester.widget<Material>(find.descendant(
        of: find.byType(CmsPageAppBar), matching: find.byType(Material),
      ).first);
      final shape = material.shape! as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(entry.$4));
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('RTL scroll header keeps cart away from physical left logo', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final base = _layout(page: 'home', transition: 'smooth_compact', height: 112);
    final layout = CmsPageLayout(page: base.page, header: CmsPageComponent(
      id: 'header', type: 'app_header', enabled: true, settings: {
        ...base.header.settings, 'logo_text': 'Kidia',
        'layout_json': {'rows': [
          {'columns': [
            {'width': 80, 'align': 'left', 'items': ['logo']},
            {'width': 20, 'align': 'right', 'items': ['cart']},
          ]},
          {'columns': [{'width': 100, 'align': 'left', 'items': ['search_bar']}]},
        ]},
      }), elements: base.elements, footer: base.footer);
    await _pumpPage(tester, layout: layout, rtl: true, actions: [
      CmsPageHeaderAction(type: 'cart', icon: Icons.shopping_bag_outlined, tooltip: 'Cart', onPressed: () {}),
    ]);
    expect(tester.getRect(find.text('Kidia')).right,
      lessThan(tester.getRect(find.byTooltip('Cart')).left));
    await tester.drag(find.byKey(const Key('cms-page-scroll')), const Offset(0, -240));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const Key('cms-page-morphing-search'))).right,
      lessThanOrEqualTo(tester.getRect(find.byTooltip('Cart')).left));
    expect(tester.takeException(), isNull);
  });
  testWidgets('compact search remains tappable after scroll and restores at top', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var searches = 0;
    await _pumpPage(tester, layout: _layout(transition: 'smooth_compact'), actions: [
      CmsPageHeaderAction(type: 'search', icon: Icons.search, tooltip: 'Search', onPressed: () => searches++),
    ]);
    await tester.drag(find.byKey(const Key('cms-page-scroll')), const Offset(0, -240));
    await tester.pumpAndSettle();
    expect(_appBar(tester).compact, isTrue);
    await tester.tap(find.text('Search products'));
    expect(searches, 1);
    await tester.drag(find.byKey(const Key('cms-page-scroll')), const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(_appBar(tester).compact, isFalse);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'collapses on every scrolled CMS page and restores only at the top',
    (WidgetTester tester) async {
      await _pumpPage(tester, layout: _layout(page: 'product'));

      expect(_appBar(tester).compact, isFalse);

      await tester.drag(
        find.byKey(const Key('cms-page-scroll')),
        const Offset(0, -240),
      );
      await tester.pump();

      expect(_appBar(tester).compact, isTrue);

      await tester.drag(
        find.byKey(const Key('cms-page-scroll')),
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();

      expect(_appBar(tester).compact, isFalse);
    },
  );

  testWidgets('stays regular when collapsed header is Off', (
    WidgetTester tester,
  ) async {
    await _pumpPage(
      tester,
      layout: _layout(collapseOnScroll: false),
    );

    await tester.drag(
      find.byKey(const Key('cms-page-scroll')),
      const Offset(0, -240),
    );
    await tester.pump();

    expect(_appBar(tester).compact, isFalse);
  });

  testWidgets('uses exact regular and collapsed header heights', (
    WidgetTester tester,
  ) async {
    await _pumpPage(
      tester,
      layout: _layout(height: 48, compactHeight: 44),
    );

    expect(_appBar(tester).preferredSize.height, 48);

    await tester.drag(
      find.byKey(const Key('cms-page-scroll')),
      const Offset(0, -240),
    );
    await tester.pumpAndSettle();

    expect(_appBar(tester).preferredSize.height, 44);
  });

  testWidgets('renders every configured collapsed header row', (
    WidgetTester tester,
  ) async {
    final Map<String, dynamic> compactLayout = <String, dynamic>{
      'rows': <Map<String, dynamic>>[
        <String, dynamic>{
          'columns': <Map<String, dynamic>>[
            <String, dynamic>{
              'width': 50,
              'align': 'left',
              'items': <String>['logo'],
            },
            <String, dynamic>{
              'width': 50,
              'align': 'right',
              'items': <String>['cart'],
            },
          ],
        },
        <String, dynamic>{
          'columns': <Map<String, dynamic>>[
            <String, dynamic>{
              'width': 100,
              'align': 'left',
              'items': <String>['search_bar'],
            },
          ],
        },
      ],
    };
    await _pumpPage(
      tester,
      layout: _layout(
        transition: 'fade_slide',
        compactHeight: 44,
        compactLayout: compactLayout,
      ),
    );

    await tester.drag(
      find.byKey(const Key('cms-page-scroll')),
      const Offset(0, -240),
    );
    await tester.pumpAndSettle();

    expect(_appBar(tester).preferredSize.height, 120);
    expect(find.text(AppConfig.storeName), findsOneWidget);
    expect(find.text('Search products'), findsOneWidget);
  });

  testWidgets('the real page controller drives the mobile collapsed header', (
    WidgetTester tester,
  ) async {
    final ScrollController controller = ScrollController();
    addTearDown(controller.dispose);
    await _pumpPage(
      tester,
      layout: _layout(page: 'home'),
      scrollController: controller,
    );

    controller.jumpTo(180);
    await tester.pump();
    expect(_appBar(tester).compact, isTrue);

    controller.jumpTo(0);
    await tester.pumpAndSettle();
    expect(_appBar(tester).compact, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('maps the five transition choices to mobile animations', (
    WidgetTester tester,
  ) async {
    const Map<String, Type> expectedRoots = <String, Type>{
      'fade': FadeTransition,
      'slide': SlideTransition,
      'fade_slide': FadeTransition,
      'scale': FadeTransition,
    };

    for (final MapEntry<String, Type> entry in expectedRoots.entries) {
      await _pumpPage(
        tester,
        layout: _layout(transition: entry.key),
      );
      final AnimatedSwitcher switcher = tester.widget<AnimatedSwitcher>(
        find.byKey(const Key('cms-page-app-bar-transition')),
      );
      final Widget child = switcher.transitionBuilder(
        const SizedBox(),
        const AlwaysStoppedAnimation<double>(1),
      );

      expect(child.runtimeType, entry.value, reason: entry.key);
      if (entry.key == 'fade_slide') {
        expect((child as FadeTransition).child, isA<SlideTransition>());
      }
      if (entry.key == 'scale') {
        expect((child as FadeTransition).child, isA<ScaleTransition>());
      }
    }

    await _pumpPage(tester, layout: _layout(transition: 'instant'));
    final AnimatedSwitcher instantSwitcher = tester.widget<AnimatedSwitcher>(
      find.byKey(const Key('cms-page-app-bar-transition')),
    );
    expect(instantSwitcher.duration, Duration.zero);
    const Widget instantChild = SizedBox();
    expect(
      instantSwitcher.transitionBuilder(
        instantChild,
        const AlwaysStoppedAnimation<double>(1),
      ),
      same(instantChild),
    );
  });

  testWidgets('maps Fast, Medium and Slow to mobile durations', (
    WidgetTester tester,
  ) async {
    const Map<String, Duration> expected = <String, Duration>{
      'fast': Duration(milliseconds: 160),
      'medium': Duration(milliseconds: 260),
      'slow': Duration(milliseconds: 420),
    };

    for (final MapEntry<String, Duration> entry in expected.entries) {
      await _pumpPage(tester, layout: _layout(speed: entry.key));
      final AnimatedSwitcher switcher = tester.widget<AnimatedSwitcher>(
        find.byKey(const Key('cms-page-app-bar-transition')),
      );
      expect(switcher.duration, entry.value, reason: entry.key);
    }
  });

  testWidgets('smooth compact speed changes the scroll-linked distance', (
    WidgetTester tester,
  ) async {
    final ScrollController slowController = ScrollController();
    final ScrollController fastController = ScrollController();
    addTearDown(slowController.dispose);
    addTearDown(fastController.dispose);

    await _pumpPage(
      tester,
      layout: _layout(
        page: 'home',
        transition: 'smooth_compact',
        speed: 'slow',
      ),
      scrollController: slowController,
    );
    slowController.jumpTo(44);
    await tester.pump();
    expect(_appBar(tester).collapseProgress, closeTo(44 / 96, .01));

    // Unmount the first scaffold so the second assertion measures a fresh
    // header rather than the previous State object during a controller swap.
    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpPage(
      tester,
      layout: _layout(
        page: 'home',
        transition: 'smooth_compact',
        speed: 'fast',
      ),
      scrollController: fastController,
    );
    fastController.jumpTo(44);
    await tester.pump();
    expect(_appBar(tester).collapseProgress, 1);
  });

  testWidgets('smooth compact transition uses Search + Cart', (
    WidgetTester tester,
  ) async {
    await _pumpPage(
      tester,
      layout: _layout(page: 'home', transition: 'smooth_compact'),
    );

    expect(find.text('Products'), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('cms-page-scroll')),
      const Offset(0, -240),
    );
    await tester.pumpAndSettle();

    expect(find.text('Products'), findsNothing);
    expect(find.text('Search products'), findsOneWidget);
  });

  testWidgets('smooth compact respects the configured collapsed layout', (
    WidgetTester tester,
  ) async {
    final CmsPageLayout base = _layout(
      page: 'home',
      transition: 'smooth_compact',
    );
    await _pumpPage(
      tester,
      layout: CmsPageLayout(
        page: base.page,
        header: CmsPageComponent(
          id: base.header.id,
          type: base.header.type,
          enabled: true,
          settings: <String, dynamic>{
            ...base.header.settings,
            'compact_layout_json': <String, dynamic>{
              'rows': <Map<String, dynamic>>[
                <String, dynamic>{
                  'columns': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'width': 100,
                      'align': 'center',
                      'items': <String>['title'],
                    },
                  ],
                },
              ],
            },
          },
        ),
        elements: base.elements,
        footer: base.footer,
      ),
    );

    await tester.drag(
      find.byKey(const Key('cms-page-scroll')),
      const Offset(0, -240),
    );
    await tester.pumpAndSettle();

    expect(find.text('Products'), findsOneWidget);
    expect(find.text('Search products'), findsNothing);
  });

  testWidgets('header outer spacing contributes to its real extent', (
    WidgetTester tester,
  ) async {
    final CmsPageLayout base = _layout(collapseOnScroll: false);
    await _pumpPage(
      tester,
      layout: CmsPageLayout(
        page: base.page,
        header: CmsPageComponent(
          id: base.header.id,
          type: base.header.type,
          enabled: true,
          settings: <String, dynamic>{
            ...base.header.settings,
            'space_up': 7,
            'space_down': 9,
          },
        ),
        elements: base.elements,
        footer: base.footer,
      ),
    );

    expect(_appBar(tester).preferredSize.height, 96);
  });

  testWidgets('renders configured logo text and its independent color', (
    WidgetTester tester,
  ) async {
    final CmsPageLayout fallback = CmsPageLayout.fallback('home');
    await _pumpPage(
      tester,
      layout: CmsPageLayout(
        page: 'home',
        header: CmsPageComponent(
          id: 'header',
          type: 'app_header',
          enabled: true,
          settings: <String, dynamic>{
            ...fallback.header.settings,
            'logo_url': '',
            'logo_text': 'My Store',
            'logo_text_color': '#C84F6A',
            'layout_json': <String, dynamic>{
              'rows': <Map<String, dynamic>>[
                <String, dynamic>{
                  'columns': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'width': 100,
                      'align': 'center',
                      'items': <String>['logo'],
                    },
                  ],
                },
              ],
            },
          },
        ),
        elements: fallback.elements,
        footer: fallback.footer,
      ),
    );

    final Text logoText = tester.widget<Text>(find.text('My Store'));
    expect(logoText.style?.color, const Color(0xFFC84F6A));
  });

  testWidgets('cart badge is visible by default with its configured shape', (
    WidgetTester tester,
  ) async {
    final CmsPageLayout fallback = CmsPageLayout.fallback('catalog');
    final CmsPageLayout layout = CmsPageLayout(
      page: 'catalog',
      header: CmsPageComponent(
        id: 'header',
        type: 'app_header',
        enabled: true,
        settings: <String, dynamic>{
          ...fallback.header.settings,
          'cart_badge_shape': 'pill',
          'cart_badge_size': 22,
          'cart_badge_background': '#C84F6A',
          'cart_badge_text_color': '#FFF4E8',
          'layout_json': <String, dynamic>{
            'rows': <Map<String, dynamic>>[
              <String, dynamic>{
                'columns': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'width': 100,
                    'align': 'center',
                    'items': <String>['cart'],
                  },
                ],
              },
            ],
          },
        },
      ),
      elements: fallback.elements,
      footer: fallback.footer,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cartBadgeCountProvider.overrideWithValue(7),
        ],
        child: MaterialApp(
          home: CmsPageScaffold(
            layout: layout,
            defaultTitle: 'Products',
            actions: <CmsPageHeaderAction>[
              CmsPageHeaderAction(
                type: 'cart',
                icon: Icons.shopping_bag_outlined,
                tooltip: 'Cart',
                onPressed: () {},
              ),
            ],
            body: const SizedBox(),
          ),
        ),
      ),
    );

    expect(find.text('7'), findsOneWidget);
    final Container badge = tester.widget<Container>(
      find.byKey(const Key('cms-cart-count-badge')),
    );
    final BoxDecoration decoration = badge.decoration! as BoxDecoration;
    expect(decoration.color, const Color(0xFFC84F6A));
    expect(decoration.borderRadius, BorderRadius.circular(11));
  });

  testWidgets('hiding the badge keeps the cart action enabled', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [cartBadgeCountProvider.overrideWithValue(7)],
        child: _cartTapApp(onTap: () => taps++, showBadge: false),
      ),
    );
    expect(find.byKey(const Key('cms-cart-count-badge')), findsNothing);
    await tester.tap(find.byKey(const Key('cart-first-tap-button')));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('the cart count stays compact without crowding two digits', (
    WidgetTester tester,
  ) async {
    final badge = find.byKey(const Key('cms-cart-count-badge'));
    for (final rtl in [false, true]) {
      for (final shape in ['circle', 'pill']) {
        for (final count in [3, 10, 99]) {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [cartBadgeCountProvider.overrideWithValue(count)],
              child: _cartTapApp(
                onTap: () {},
                rtl: rtl,
                badgeShape: shape,
                badgeSize: 18,
              ),
            ),
          );
          await tester.pumpAndSettle();
          final badgeRect = tester.getRect(badge);
          final labelRect = tester.getRect(
            find.descendant(of: badge, matching: find.text('$count')),
          );
          expect(badgeRect.height, 18);
          if (count < 10 || shape == 'circle') {
            expect(badgeRect.width, 18, reason: '$shape count=$count rtl=$rtl');
          } else {
            expect(badgeRect.width, inInclusiveRange(18, 28));
          }
          expect(labelRect.center, badgeRect.center);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      }
    }
  });

  testWidgets(
    'cart opens on the first tap over its badge in either direction',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final button = find.byKey(const Key('cart-first-tap-button'));
      final badge = find.byKey(const Key('cms-cart-count-badge'));
      for (final rtl in [false, true]) {
        for (final compact in [false, true]) {
          var taps = 0;
          await tester.pumpWidget(
            ProviderScope(
              overrides: [cartBadgeCountProvider.overrideWithValue(99)],
              child: _cartTapApp(
                onTap: () => taps++,
                rtl: rtl,
                compact: compact,
              ),
            ),
          );
          await tester.pumpAndSettle();

          final buttonRect = tester.getRect(button);
          final badgeRect = tester.getRect(badge);
          final target = buttonRect.intersect(badgeRect);
          expect(target.isEmpty, isFalse);
          await tester.tapAt(target.center);
          expect(
            taps,
            1,
            reason: 'badge swallowed tap: compact=$compact, rtl=$rtl',
          );
          expect(badgeRect.left, greaterThanOrEqualTo(buttonRect.left));
          expect(badgeRect.top, greaterThanOrEqualTo(buttonRect.top));
          expect(badgeRect.right, lessThanOrEqualTo(buttonRect.right));
          expect(badgeRect.bottom, lessThanOrEqualTo(buttonRect.bottom));
          await tester.pumpWidget(const SizedBox.shrink());
        }
      }
    },
  );

  testWidgets(
    'an in-progress cart tap survives the badge appearing or disappearing',
    (WidgetTester tester) async {
      final container = ProviderContainer(
        overrides: [cartBadgeCountProvider.overrideWithValue(0)],
      );
      addTearDown(container.dispose);
      var taps = 0;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: _cartTapApp(onTap: () => taps++),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.byKey(const Key('cart-first-tap-button'));
      final badge = find.byKey(const Key('cms-cart-count-badge'));

      for (final nextCount in [7, 0]) {
        final oldButton = tester.element(button);
        final expectedTaps = taps + 1;
        final gesture = await tester.startGesture(tester.getCenter(button));
        container.updateOverrides([
          cartBadgeCountProvider.overrideWithValue(nextCount),
        ]);
        await tester.pump();
        expect(badge, nextCount == 0 ? findsNothing : findsOneWidget);
        await gesture.up();
        await tester.pumpAndSettle();
        expect(
          taps,
          expectedTaps,
          reason: 'badge update dropped the pending tap',
        );
        expect(tester.element(button), same(oldButton));
      }
    },
  );
}

Widget _cartTapApp({
  required VoidCallback onTap,
  bool rtl = false,
  bool compact = false,
  String badgeShape = 'pill',
  double badgeSize = 30,
  bool? showBadge,
}) {
  final base = CmsPageLayout.fallback('product');
  const rows = {
    'rows': [
      {
        'columns': [
          {
            'width': 20,
            'align': 'left',
            'items': ['back'],
          },
          {
            'width': 60,
            'align': 'center',
            'items': ['title'],
          },
          {
            'width': 20,
            'align': 'right',
            'items': ['cart'],
          },
        ],
      },
    ],
  };
  final layout = CmsPageLayout(
    page: base.page,
    header: CmsPageComponent(
      id: base.header.id,
      type: base.header.type,
      enabled: true,
      settings: {
        ...base.header.settings,
        'layout_json': rows,
        'compact_layout_json': rows,
        'show_cart_badge': ?showBadge,
        'cart_badge_shape': badgeShape,
        'cart_badge_size': badgeSize,
      },
    ),
    elements: base.elements,
    footer: base.footer,
  );
  return MaterialApp(
    builder: (context, child) => Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: child!,
    ),
    home: Scaffold(
      appBar: CmsPageAppBar(
        layout: layout,
        defaultTitle: 'Product',
        compact: compact,
        actions: [
          CmsPageHeaderAction(
            key: const Key('cart-first-tap-button'),
            type: 'cart',
            icon: Icons.shopping_bag_outlined,
            tooltip: 'Cart',
            onPressed: onTap,
          ),
        ],
      ),
    ),
  );
}

CmsPageAppBar _appBar(WidgetTester tester) => tester.widget<CmsPageAppBar>(
  find.byType(CmsPageAppBar),
);

Future<void> _pumpPage(
  WidgetTester tester, {
  required CmsPageLayout layout,
  ScrollController? scrollController,
  List<CmsPageHeaderAction> actions = const [],
  bool rtl = false,
}) {
  return tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
      builder: (context, child) => Directionality(textDirection: rtl ? TextDirection.rtl : TextDirection.ltr, child: child!),
      home: CmsPageScaffold(
        layout: layout,
        defaultTitle: 'Products',
        actions: actions,
        scrollController: scrollController,
        body: ListView.builder(
          key: const Key('cms-page-scroll'),
          controller: scrollController,
          itemExtent: 72,
          itemCount: 40,
          itemBuilder: (BuildContext context, int index) => Text('Item $index'),
        ),
      ),
      ),
    ),
  );
}

CmsPageLayout _layout({
  String page = 'catalog',
  bool collapseOnScroll = true,
  String transition = 'fade_slide',
  String speed = 'medium',
  double height = 80,
  double compactHeight = 52,
  Map<String, dynamic>? compactLayout,
}) {
  const Map<String, dynamic> regularLayout = <String, dynamic>{
    'rows': <Map<String, dynamic>>[
      <String, dynamic>{
        'columns': <Map<String, dynamic>>[
          <String, dynamic>{
            'width': 100,
            'align': 'center',
            'items': <String>['title'],
          },
        ],
      },
    ],
  };
  const Map<String, dynamic> defaultCompactLayout = <String, dynamic>{
    'rows': <Map<String, dynamic>>[
      <String, dynamic>{
        'columns': <Map<String, dynamic>>[
          <String, dynamic>{
            'width': 84,
            'align': 'left',
            'items': <String>['search_bar'],
          },
          <String, dynamic>{
            'width': 16,
            'align': 'right',
            'items': <String>['cart'],
          },
        ],
      },
    ],
  };

  return CmsPageLayout(
    page: page,
    header: CmsPageComponent(
      id: 'header',
      type: 'app_header',
      enabled: true,
      settings: <String, dynamic>{
        'collapse_on_scroll': collapseOnScroll,
        'collapse_transition': transition,
        'collapse_speed': speed,
        'search_placeholder': 'Search products',
        'layout_json': regularLayout,
        'compact_layout_json': compactLayout ?? defaultCompactLayout,
        'height': height,
        'compact_height': compactHeight,
      },
    ),
    elements: const <CmsPageComponent>[],
    footer: const CmsPageComponent(
      id: 'footer',
      type: 'app_footer',
      enabled: false,
      settings: <String, dynamic>{},
    ),
  );
}

