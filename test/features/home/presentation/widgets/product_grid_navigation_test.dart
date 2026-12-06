import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/features/home/data/models/home_block_model.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';
import 'package:mobishop_store_app/shared/widgets/product/shared_product_card_provider.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_grid.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card_data.dart';

final _items = List.generate(
  8,
  (i) => StoreProductCardData(
    id: i + 1,
    name: 'Product $i',
    images: const [],
    currentPrice: '10 EGP',
    regularPrice: '',
    isDiscounted: false,
    isInStock: true,
    isOnSale: false,
    averageRating: 0,
    reviewCount: 0,
  ),
);
Finder _button(String direction) =>
    find.byKey(ValueKey('product-carousel-$direction'));
Future<void> _pump(
  WidgetTester tester, {
  TextDirection direction = TextDirection.ltr,
  Map<String, dynamic> settings = const {},
  ScrollController? controller,
  int count = 8,
  bool reduced = false,
  double width = 390,
  double itemWidth = 164,
  ValueChanged<int>? onTap,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 900),
          disableAnimations: reduced,
        ),
        child: Directionality(
          textDirection: direction,
          child: Scaffold(
            body: CatalogProductGrid(
              sliver: false,
              horizontal: true,
              itemWidth: itemWidth,
              scrollController: controller,
              items: _items.take(count).toList(),
              settings: CmsPageComponent(
                id: 'products',
                type: 'product_grid',
                enabled: true,
                settings: {
                  'show_name': false,
                  'quick_add_enabled': false,
                  'show_wishlist': false,
                  ...settings,
                },
              ),
              onTap: onTap == null
                  ? (_) => null
                  : (index) =>
                        () => onTap(index),
            ),
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
}

void main() {
  for (final entry in <String, List<Object?>>{
    'invalid or blank': [null, '', ' ', 'invalid', false, double.nan, 'NaN'],
    'out-of-range': [-1, -0.01, 24.01, 25, double.infinity, -double.infinity, '25'],
  }.entries) {
    testWidgets('Catalog ${entry.key} arrow gap preserves legacy geometry', (
      tester,
    ) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final direction in TextDirection.values) {
        for (final position in ['sides', 'top', 'bottom']) {
          final settings = <String, dynamic>{
            'columns': 2,
            'show_arrows': true,
            'arrow_placement': 'outside',
            'arrow_position': position,
            'arrow_size': 22,
          };
          await _pump(
            tester,
            direction: direction,
            itemWidth: 260,
            settings: settings,
          );
          await tester.pumpAndSettle();
          List<Rect> geometry() => [
            tester.getRect(find.byType(ListView)),
            tester.getRect(find.byKey(const ValueKey<int>(1))),
            tester.getRect(find.byKey(const ValueKey<int>(2))),
            tester.getRect(_button('previous')),
            tester.getRect(_button('next')),
          ];
          final legacy = geometry();
          if (position == 'sides') {
            expect(legacy.first.left, 32);
            expect(legacy.first.right, 390 - 32);
            expect(legacy.last.width, 32);
          }
          for (final value in entry.value) {
            await _pump(
              tester,
              direction: direction,
              itemWidth: 260,
              settings: {...settings, 'arrow_gap': value},
            );
            await tester.pumpAndSettle();
            expect(
              geometry(),
              legacy,
              reason: '$direction/$position arrow_gap=$value',
            );
            expect(tester.takeException(), isNull);
          }
        }
      }
    });
  }
  for (final direction in TextDirection.values) {
    for (final width in [320.0, 390.0, 430.0]) {
      testWidgets(
        'arrow gap reclaims two full Catalog slots $direction $width',
        (tester) async {
          final controller = ScrollController();
          addTearDown(controller.dispose);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final tapped = <int>[];
          var previousWidth = 0.0;
          for (final gap in [24.0, 6.0, 0.0]) {
            await _pump(
              tester,
              width: width,
              direction: direction,
              controller: controller,
              itemWidth: 260,
              onTap: tapped.add,
              settings: {
                'columns': 2,
                'show_arrows': true,
                'arrow_placement': 'outside',
                'arrow_position': 'sides',
                'arrow_size': 22,
                'arrow_gap': gap,
              },
            );
            await tester.pumpAndSettle();
            controller.jumpTo(0);
            await tester.pumpAndSettle();
            final viewport = tester.getRect(find.byType(ListView));
            final cardWidth = (width - 2 * (26 + gap) - 12) / 2;
            final left = tester.getRect(
              _button(direction == TextDirection.ltr ? 'previous' : 'next'),
            );
            final right = tester.getRect(
              _button(direction == TextDirection.ltr ? 'next' : 'previous'),
            );
            expect(left.left, 0);
            expect(right.right, width);
            expect(left.width, 26);
            expect(right.width, 26);
            expect(viewport.left - left.right, closeTo(gap, .01));
            expect(right.left - viewport.right, closeTo(gap, .01));
            expect(cardWidth, greaterThan(previousWidth));
            previousWidth = cardWidth;
            void complete(int id) {
              final rect = tester.getRect(find.byKey(ValueKey<int>(id)));
              expect(rect.width, closeTo(cardWidth, .01));
              expect(rect.left, greaterThanOrEqualTo(viewport.left - .01));
              expect(rect.right, lessThanOrEqualTo(viewport.right + .01));
              expect(rect.bottom, lessThanOrEqualTo(viewport.bottom + .01));
            }

            complete(1);
            complete(2);
            await tester.tap(_button('next'));
            await tester.pumpAndSettle();
            expect(controller.offset, closeTo(cardWidth + 12, .01));
            complete(2);
            complete(3);
            controller.jumpTo(controller.position.maxScrollExtent);
            await tester.pumpAndSettle();
            complete(7);
            complete(8);
            await tester.tap(find.byKey(const ValueKey<int>(8)));
            expect(tapped.last, 7);
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
    for (final position in ['top', 'bottom']) {
      testWidgets('Catalog outside $position gap is vertical only $direction', (
        tester,
      ) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        for (final gap in [0.0, 6.0, 24.0]) {
          await _pump(
            tester,
            direction: direction,
            settings: {
              'show_arrows': true,
              'arrow_placement': 'outside',
              'arrow_position': position,
              'arrow_gap': gap,
            },
          );
          await tester.pumpAndSettle();
          final viewport = tester.getRect(find.byType(ListView));
          final arrow = tester.getRect(_button('next'));
          expect(
            position == 'top'
                ? viewport.top - arrow.bottom
                : arrow.top - viewport.bottom,
            closeTo(gap, .01),
          );
          expect(tester.getSize(find.byKey(const ValueKey<int>(1))).width, 164);
          expect(tester.takeException(), isNull);
        }
      });
    }
  }
  for (final position in ['sides', 'top', 'bottom']) {
    for (final arrows in [true, false]) {
      testWidgets('Catalog inside/off ignores arrow gap $position $arrows', (
        tester,
      ) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        Rect? before;
        for (final gap in [null, 0, 24]) {
          await _pump(
            tester,
            settings: {
              'show_arrows': arrows,
              'arrow_placement': arrows ? 'inside' : 'outside',
              'arrow_position': position,
              'arrow_gap': ?gap,
            },
          );
          await tester.pumpAndSettle();
          final rect = tester.getRect(find.byType(ListView));
          if (before != null) expect(rect, before);
          before = rect;
          expect(tester.getSize(find.byKey(const ValueKey<int>(1))).width, 164);
          expect(tester.takeException(), isNull);
        }
      });
    }
  }
  test('Home carries explicit arrow gap into the shared Catalog settings', () {
    final value = HomeBlockModel.fromJson({
      'id': 'gap',
      'type': 'product_grid',
      'enabled': true,
      'data': {
        'items': <dynamic>[],
        'catalog_settings': {'columns': 2, 'arrow_gap': 24},
        'arrow_gap': 0,
      },
    }) as ProductGridBlock;
    expect(value.catalogSettings!['arrow_gap'], 0);
    expect(value.catalogSettings!['columns'], 2);
  });

  for (final direction in TextDirection.values) {
    for (final iconSize in [22.0, 36.0]) {
      testWidgets(
        'outside sides keep two complete products on resize $direction $iconSize',
        (tester) async {
          final controller = ScrollController();
          addTearDown(controller.dispose);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final tapped = <int>[];
          final settings = {
            'show_arrows': true,
            'arrow_placement': 'outside',
            'arrow_position': 'sides',
            'arrow_size': iconSize,
          };
          final rail = iconSize == 22 ? 32.0 : 40.0;
          for (final width in [320.0, 390.0, 430.0]) {
            await _pump(
              tester,
              width: width,
              direction: direction,
              controller: controller,
              settings: settings,
              onTap: tapped.add,
            );
            await tester.pumpAndSettle();
            final viewport = tester.getRect(find.byType(ListView));
            final expectedWidth = ((width - rail * 2 - 12) / 2)
                .clamp(1, 164)
                .toDouble();
            expect(viewport.left, rail);
            expect(viewport.right, width - rail);
            void complete(int id) {
              final card = tester.getRect(find.byKey(ValueKey<int>(id)));
              expect(card.left, greaterThanOrEqualTo(viewport.left - .01));
              expect(card.right, lessThanOrEqualTo(viewport.right + .01));
              expect(card.width, closeTo(expectedWidth, .01));
            }

            // Resizing after a page movement retains a whole-card boundary.
            final first =
                (controller.offset / (expectedWidth + 12)).round() + 1;
            complete(first);
            complete(first + 1);
            for (final button in [_button('previous'), _button('next')]) {
              final rect = tester.getRect(button);
              expect(rect.width, rail);
              expect(rect.height, 48);
              expect(rect.overlaps(viewport), isFalse);
              final icon = tester.getRect(
                find.descendant(of: button, matching: find.byType(Icon)),
              );
              expect(rect.contains(icon.topLeft), isTrue);
              expect(
                rect.contains(icon.bottomRight - const Offset(.01, .01)),
                isTrue,
              );
            }
            await tester.tap(_button('next'));
            await tester.pumpAndSettle();
            expect(
              controller.offset,
              closeTo(first * (expectedWidth + 12), .01),
            );
            complete(first + 1);
            complete(first + 2);
            await tester.tap(find.byKey(ValueKey<int>(first + 2)));
            expect(tapped.last, first + 1);
            await tester.tap(_button('previous'));
            await tester.pumpAndSettle();
            complete(first);
            complete(first + 1);
            await tester.tap(_button('next'));
            await tester.pumpAndSettle();
            final beforeLastPage = controller.offset;
            controller.jumpTo(controller.position.maxScrollExtent);
            await tester.pumpAndSettle();
            complete(7);
            complete(8);
            expect(
              tester.widget<IconButton>(_button('next')).onPressed,
              isNull,
            );
            await tester.tap(find.byKey(const ValueKey<int>(8)));
            expect(tapped.last, 7);
            await tester.tap(_button('previous'));
            await tester.pumpAndSettle();
            complete(6);
            complete(7);
            controller.jumpTo(beforeLastPage);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
  }
  testWidgets(
    'outside sides keep explicit padding and configured width ceiling',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _pump(
        tester,
        width: 430,
        itemWidth: 110,
        controller: controller,
        settings: {
          'show_arrows': true,
          'arrow_placement': 'outside',
          'padding_horizontal': 9,
        },
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(ListView)).left, 32 + 9);
      expect(tester.getSize(find.byKey(const ValueKey<int>(1))).width, 110);
      await _pump(
        tester,
        width: 320,
        count: 2,
        controller: controller,
        settings: {'show_arrows': true, 'arrow_placement': 'outside'},
      );
      await tester.pumpAndSettle();
      expect(_button('next'), findsNothing);
      expect(controller.position.maxScrollExtent, 0);
      expect(tester.takeException(), isNull);
    },
  );
  for (final placement in ['inside', 'outside']) {
    for (final position in ['sides', 'top', 'bottom']) {
      for (final direction in TextDirection.values) {
        testWidgets('arrow placement $placement $position $direction', (
          tester,
        ) async {
          final controller = ScrollController();
          addTearDown(controller.dispose);
          final tapped = <int>[];
          final values = {
            'show_arrows': true,
            'arrow_position': position,
            'arrow_placement': placement,
            'arrow_size': 36,
          };
          await _pump(
            tester,
            direction: direction,
            controller: controller,
            settings: values,
            onTap: tapped.add,
          );
          await tester.pumpAndSettle();
          final viewport = tester.getRect(find.byType(ListView));
          for (final button in [_button('previous'), _button('next')]) {
            final rect = tester.getRect(button);
            if (placement == 'inside') {
              expect(viewport.contains(rect.center), isTrue);
            } else {
              expect(rect.overlaps(viewport), isFalse);
            }
            expect(
              rect.width,
              placement == 'outside' && position == 'sides'
                  ? 40
                  : greaterThanOrEqualTo(48),
            );
          }
          expect(
            tester.getSize(find.byKey(const ValueKey<int>(1))).width,
            placement == 'outside' && position == 'sides' ? 149 : 164,
          );
          await tester.tap(_button('next'));
          await tester.pumpAndSettle();
          expect(controller.offset, greaterThan(0));
          expect(tapped, isEmpty);
          // External gutters must disappear if the full content fits after refresh.
          await _pump(
            tester,
            direction: direction,
            controller: controller,
            settings: values,
            count: 2,
          );
          await tester.pumpAndSettle();
          expect(_button('next'), findsNothing);
          await _pump(
            tester,
            direction: direction,
            controller: controller,
            settings: values,
            count: 8,
          );
          await tester.pumpAndSettle();
          expect(_button('next'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  for (final position in ['sides', 'top', 'bottom']) {
    for (final direction in TextDirection.values) {
      testWidgets(
        'position $position keeps product size and center tap $direction',
        (tester) async {
          final controller = ScrollController();
          addTearDown(controller.dispose);
          final tapped = <int>[];
          await _pump(
            tester,
            direction: direction,
            controller: controller,
            onTap: tapped.add,
          );
          final viewportSize = tester.getSize(find.byType(ListView));
          final cardSize = tester.getSize(find.byKey(const ValueKey<int>(1)));
          await _pump(
            tester,
            direction: direction,
            controller: controller,
            onTap: tapped.add,
            settings: {'show_arrows': true, 'arrow_position': position},
          );
          final viewport = tester.getRect(find.byType(ListView));
          expect(viewport.size, viewportSize);
          expect(tester.getSize(find.byKey(const ValueKey<int>(1))), cardSize);
          expect(cardSize.width, 164);
          for (final directionName in ['previous', 'next']) {
            final finder = _button(directionName);
            final rect = tester.getRect(finder);
            expect(rect.width, greaterThanOrEqualTo(48));
            expect(rect.height, greaterThanOrEqualTo(48));
            if (position == 'top') {
              expect(rect.bottom, lessThanOrEqualTo(viewport.top));
            } else if (position == 'bottom') {
              expect(rect.top, greaterThanOrEqualTo(viewport.bottom));
            } else {
              expect(rect.center.dy, closeTo(viewport.center.dy, .01));
            }
            final iconFinder = find.descendant(
              of: finder,
              matching: find.byType(Icon),
            );
            final icon = tester.widget<Icon>(iconFinder);
            final glyph = find.descendant(
              of: iconFinder,
              matching: find.byType(RichText),
            );
            final scale = tester
                .renderObject(glyph)
                .getTransformTo(tester.renderObject(iconFinder))
                .storage[0];
            final logical = icon.icon == Icons.chevron_left ? -1.0 : 1.0;
            expect(scale.abs(), closeTo(1, .001));
            expect(
              logical * scale,
              (directionName == 'previous' ? -1 : 1) *
                  (direction == TextDirection.rtl ? -1 : 1),
            );
          }
          expect(
            tester.widget<IconButton>(_button('previous')).onPressed,
            isNull,
          );
          await tester.tap(find.byKey(const ValueKey<int>(1)));
          expect(tapped, [0]);
          await tester.tap(_button('next'));
          await tester.pumpAndSettle();
          expect(controller.offset, greaterThan(0));
          expect(
            tester.widget<IconButton>(_button('previous')).onPressed,
            isNotNull,
          );
          controller.jumpTo(controller.position.maxScrollExtent);
          await tester.pump();
          expect(tester.widget<IconButton>(_button('next')).onPressed, isNull);
          await _pump(
            tester,
            direction: direction,
            controller: controller,
            settings: {'show_arrows': false, 'arrow_position': position},
          );
          expect(_button('next'), findsNothing);
          expect(tester.getSize(find.byType(ListView)), viewportSize);
          expect(tester.takeException(), isNull);
        },
      );
    }
    testWidgets('position $position has no controls without overflow', (
      tester,
    ) async {
      for (final count in [0, 1, 2]) {
        await _pump(
          tester,
          count: count,
          settings: {'show_arrows': true, 'arrow_position': position},
        );
        expect(_button('next'), findsNothing);
        expect(_button('previous'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    });
  }

  test(
    'Home-only arrow fields merge into local catalog settings without losing appearance',
    () {
      final block =
          HomeBlockModel.fromJson({
                'id': 'p',
                'type': 'product_grid',
                'enabled': true,
                'data': {
                  'items': <dynamic>[],
                  'catalog_settings': {'card_radius': 6},
                  'show_arrows': true,
                  'arrow_style': 'plain',
                  'arrow_position': 'bottom',
                  'arrow_size': 25,
                  'arrow_color': '#123456',
                  'arrow_background': '#ABCDEF',
                },
              })
              as ProductGridBlock;
      expect(block.catalogSettings!['card_radius'], 6);
      expect(block.catalogSettings!['show_arrows'], true);
      expect(block.catalogSettings!['arrow_position'], 'bottom');
    },
  );
  for (final unified in [true, false]) {
    for (final layout in ['grid', 'carousel']) {
      testWidgets(
        'Home MORE below products keeps action and title $unified $layout',
        (tester) async {
          HomeAction? action;
          final block = ProductGridBlock(
            id: 'more',
            enabled: true,
            title: 'Section title',
            subtitle: null,
            items: const [
              HomeProductItem(
                id: 1,
                name: 'Outfit',
                imageUrl: '',
                price: '10',
                regularPrice: null,
                currencyCode: 'EGP',
                currencySymbol: 'EGP',
                inStock: true,
                badge: null,
                rating: 0,
                reviewCount: 0,
                discountPercent: 0,
                action: HomeAction(type: 'product', value: '1'),
              ),
            ],
            columns: 2,
            layout: layout,
            itemWidth: 164,
            showViewAll: true,
            viewAllLabel: 'MORE',
            viewAllAction: const HomeAction(type: 'category', value: '84'),
            cardStyle: 'outlined',
            imageRatio: 1,
            cardRadius: 6,
            showName: false,
            showPrice: true,
            showRegularPrice: false,
            showBadge: false,
            showRating: false,
            quickAddEnabled: false,
            catalogSettings: unified
                ? const {
                    'show_name': false,
                    'quick_add_enabled': false,
                    'show_wishlist': false,
                    'show_price': true,
                  }
                : null,
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [sharedProductCardProvider.overrideWithValue(null)],
              child: MaterialApp(
                home: Scaffold(
                  body: ProductGridBlockWidget(
                    block: block,
                    onAction: (a) => action = a,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final more = find.byKey(const ValueKey('home-products-more-more'));
          expect(find.text('MORE'), findsOneWidget);
          expect(
            tester.getTopLeft(more).dy,
            greaterThan(tester.getBottomLeft(find.text('10 EGP').first).dy),
          );
          expect(
            tester.getBottomLeft(find.text('Section title')).dy,
            lessThan(tester.getTopLeft(more).dy),
          );
          await tester.tap(more);
          expect(action?.type, 'category');
          expect(action?.value, '84');
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  for (final direction in TextDirection.values) {
    testWidgets(
      'arrows scroll logical next/previous and endpoints $direction',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await _pump(
          tester,
          direction: direction,
          controller: controller,
          settings: {'show_arrows': true},
        );
        expect(
          tester.widget<IconButton>(_button('previous')).onPressed,
          isNull,
        );
        expect(tester.widget<IconButton>(_button('next')).onPressed, isNotNull);
        final viewport = tester.getRect(find.byType(ListView));
        final previous = tester.getRect(_button('previous'));
        final next = tester.getRect(_button('next'));
        expect(previous.center.dy, closeTo(viewport.center.dy, .1));
        expect(next.center.dy, closeTo(viewport.center.dy, .1));
        expect(
          direction == TextDirection.ltr ? previous.left : next.left,
          greaterThanOrEqualTo(viewport.left),
        );
        await tester.tap(_button('next'));
        await tester.pumpAndSettle();
        expect(controller.offset, greaterThan(0));
        await tester.tap(_button('previous'));
        await tester.pumpAndSettle();
        expect(controller.offset, closeTo(0, .1));
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pump();
        expect(tester.widget<IconButton>(_button('next')).onPressed, isNull);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('painted arrow direction mirrors exactly once for LTR and RTL', (
    tester,
  ) async {
    for (final direction in TextDirection.values) {
      await _pump(
        tester,
        direction: direction,
        settings: {'show_arrows': true},
      );
      for (final next in [false, true]) {
        final button = _button(next ? 'next' : 'previous');
        final iconFinder = find.descendant(
          of: button,
          matching: find.byType(Icon),
        );
        final icon = tester.widget<Icon>(iconFinder);
        final glyph = find.descendant(
          of: iconFinder,
          matching: find.byType(RichText),
        );
        final paintScale = tester
            .renderObject(glyph)
            .getTransformTo(tester.renderObject(iconFinder))
            .storage[0];
        final glyphDirection = icon.icon == Icons.chevron_left ? -1.0 : 1.0;
        final expected =
            (next ? 1.0 : -1.0) * (direction == TextDirection.rtl ? -1.0 : 1.0);
        expect(paintScale.abs(), closeTo(1, .001));
        expect(
          glyphDirection * paintScale,
          expected,
          reason:
              'The actual painted ${next ? 'next' : 'previous'} arrow '
              'must follow $direction without a second manual mirror.',
        );
      }
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('old data arrows off and empty or non-overflow has none', (
    tester,
  ) async {
    await _pump(tester);
    expect(_button('next'), findsNothing);
    for (final count in [0, 1, 2]) {
      await _pump(tester, count: count, settings: {'show_arrows': true});
      expect(_button('next'), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });
  testWidgets('styles size clamp colors bottom position and reduced motion', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    for (final style in ['circle', 'rounded', 'plain']) {
      await _pump(
        tester,
        controller: controller,
        reduced: true,
        settings: {
          'show_arrows': true,
          'arrow_style': style,
          'arrow_position': 'bottom',
          'arrow_size': 99,
          'arrow_color': '#123456',
          'arrow_background': '#ABCDEF',
        },
      );
      final button = tester.widget<IconButton>(_button('next'));
      expect(button.iconSize, 36);
      expect(button.color, const Color(0xFF123456));
      expect(
        button.style!.backgroundColor!.resolve({}),
        style == 'plain' ? Colors.transparent : const Color(0xFFABCDEF),
      );
      expect(
        tester.getTopLeft(_button('next')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.byType(ListView)).dy),
      );
      controller.jumpTo(0);
      await tester.pump();
      await tester.tap(_button('next'));
      await tester.pump();
      expect(controller.offset, closeTo(176, .1));
    }
    expect(tester.takeException(), isNull);
  });
  testWidgets('three-digit saved arrow colors expand to their RGB values', (
    tester,
  ) async {
    await _pump(
      tester,
      settings: {
        'show_arrows': true,
        'arrow_color': '#aBc',
        'arrow_background': '#1F9',
      },
    );
    final button = tester.widget<IconButton>(_button('next'));
    expect(button.color, const Color(0xFFAABBCC));
    expect(button.style!.backgroundColor!.resolve({}), const Color(0xFF11FF99));
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'external controller replacement detaches listeners and ownership remains external',
    (tester) async {
      final first = ScrollController(), second = ScrollController();
      await _pump(tester, controller: first, settings: {'show_arrows': true});
      expect(first.hasClients, true);
      await _pump(tester, controller: second, settings: {'show_arrows': true});
      expect(first.hasClients, false);
      expect(second.hasClients, true);
      await tester.pumpWidget(const SizedBox());
      first.addListener(() {});
      second.addListener(() {});
      first.dispose();
      second.dispose();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'arrow visibility changes preserve card viewport geometry and internal controller',
    (tester) async {
      await _pump(tester, settings: {'show_arrows': true});
      final before = tester.getRect(find.byType(ListView));
      expect(_button('next'), findsOneWidget);
      await _pump(tester, settings: {'show_arrows': false});
      expect(_button('next'), findsNothing);
      expect(tester.getRect(find.byType(ListView)), before);
      await _pump(tester, settings: {'show_arrows': true, 'arrow_size': 1});
      expect(tester.widget<IconButton>(_button('next')).iconSize, 16);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'MORE uses legacy fallback and null action is disabled; hidden stays absent',
    (tester) async {
      for (final visible in [true, false]) {
        final block =
            HomeBlockModel.fromJson({
                  'id': 'fallback',
                  'type': 'product_grid',
                  'enabled': true,
                  'data': {
                    'items': <dynamic>[],
                    'show_view_all': visible,
                    'catalog_settings': {'show_name': false},
                  },
                })
                as ProductGridBlock;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [sharedProductCardProvider.overrideWithValue(null)],
            child: MaterialApp(
              home: Scaffold(
                body: ProductGridBlockWidget(
                  block: block,
                  onAction: (_) => fail('No action may run'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final more = find.byKey(const ValueKey('home-products-more-fallback'));
        expect(more, visible ? findsOneWidget : findsNothing);
        if (visible) {
          expect(find.text('View all'), findsOneWidget);
          expect(tester.widget<TextButton>(more).onPressed, isNull);
        }
        expect(tester.takeException(), isNull);
      }
    },
  );
}
