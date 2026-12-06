import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_frame.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';
import 'package:mobishop_store_app/features/home/data/models/home_block_model.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/quick_links_carousel.dart';

QuickLinksBlock block(Map<String, dynamic> settings, {int count = 7}) =>
    HomeBlockModel.fromJson({
          'id': 'links',
          'type': 'quick_links',
          'enabled': true,
          'data': {
            'columns': 3,
            'items': List.generate(
              count,
              (i) => {
                'id': '$i',
                'image_url': 'https://example.com/$i.webp',
                'label': 'Link $i',
                'action': {'type': 'category', 'value': '$i'},
              },
            ),
            ...settings,
          },
        })
        as QuickLinksBlock;

Future<void> pumpRow(
  WidgetTester tester,
  QuickLinksBlock value, {
  TextDirection direction = TextDirection.ltr,
  bool reducedMotion = false,
  bool offscreen = false,
  double width = 330,
  ValueChanged<int>? onTap,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 800),
            disableAnimations: reducedMotion,
          ),
          child: Directionality(
            textDirection: direction,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  if (offscreen) const SizedBox(height: 2000),
                  SizedBox(
                    width: width,
                    child: QuickLinksCarousel(
                      block: value,
                      height: 120,
                      itemWidth: 100,
                      gap: 15,
                      itemBuilder: (_, i) => SizedBox(
                        width: 100,
                        child: InkWell(
                          key: ValueKey('link-$i'),
                          onTap: () => onTap?.call(i),
                          child: Text('Link $i'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

double offset(WidgetTester tester) =>
    tester.widget<ListView>(find.byType(ListView)).controller!.offset;
Finder next() => find.byKey(const ValueKey('quick-links-next'));
Finder previous() => find.byKey(const ValueKey('quick-links-previous'));

Future<void> finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 20));
  expect(tester.takeException(), isNull);
}

void main() {
  test('QuickLinks arrow gap is nullable and bounded', () {
    expect(block({}).arrowGap, isNull);
    for (final value in [null, '']) {
      expect(block({'arrow_gap': value}).arrowGap, isNull);
    }
    for (final value in [0, 6, 24, '6']) {
      expect(block({'arrow_gap': value}).arrowGap, double.parse('$value'));
    }
    for (final value in [
      -1,
      25,
      'invalid',
      double.nan,
      double.infinity,
      'NaN',
    ]) {
      expect(() => block({'arrow_gap': value}), throwsFormatException);
    }
  });
  for (final direction in TextDirection.values) {
    for (final width in [320.0, 390.0, 430.0]) {
      testWidgets(
        'QuickLinks gap fits two complete artworks $direction $width',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 800);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final tapped = <String>[];
          var lastSlotWidth = 0.0;
          for (final gap in [24.0, 6.0, 0.0]) {
            final value = block({
              'columns': 2,
              'layout': 'carousel',
              'image_shape': 'square',
              'item_size': 140,
              'gap': 4,
              'content_scale': 120,
              'show_labels': true,
              'show_arrows': true,
              'arrow_position': 'sides',
              'arrow_placement': 'outside',
              'arrow_size': 22,
              'arrow_gap': gap,
              'loop': false,
            }, count: 8);
            await tester.pumpWidget(
              ProviderScope(
                child: MaterialApp(
                  home: Directionality(
                    textDirection: direction,
                    child: Scaffold(
                      body: HomeBlockFrame(
                        block: value,
                        child: QuickLinksBlockWidget(
                          block: value,
                          onAction: (action) => tapped.add(action.value),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            await tester.pump();
            final controller = tester
                .widget<ListView>(find.byType(ListView))
                .controller!;
            controller.jumpTo(0);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            await tester.pump();
            final viewport = tester.getRect(find.byType(ListView));
            final left = tester.getRect(
              direction == TextDirection.ltr ? previous() : next(),
            );
            final right = tester.getRect(
              direction == TextDirection.ltr ? next() : previous(),
            );
            expect(left.left, 0);
            expect(right.right, width);
            expect(left.width, 26);
            expect(right.width, 26);
            expect(viewport.left - left.right, closeTo(gap, .01));
            expect(right.left - viewport.right, closeTo(gap, .01));
            Finder artwork(int i) => find.byWidgetPredicate(
              (widget) =>
                  widget is AppNetworkImage &&
                  widget.imageUrl == 'https://example.com/$i.webp',
            );
            final slot = tester.getRect(
              find
                  .ancestor(of: artwork(0), matching: find.byType(InkWell))
                  .first,
            );
            expect(slot.width, greaterThan(lastSlotWidth));
            lastSlotWidth = slot.width;
            Future<void> complete(int start) async {
              for (var i = start; i < start + 2; i++) {
                for (final finder in [artwork(i), find.text('Link $i')]) {
                  final rect = tester.getRect(finder);
                  expect(rect.left, greaterThanOrEqualTo(viewport.left - .01));
                  expect(rect.right, lessThanOrEqualTo(viewport.right + .01));
                  expect(rect.bottom, lessThanOrEqualTo(viewport.bottom + .01));
                }
                await tester.tap(artwork(i));
                expect(tapped.last, '$i');
              }
            }

            await complete(0);
            await tester.tap(next());
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            await tester.pump();
            await complete(2);
            controller.jumpTo(controller.position.maxScrollExtent);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            await tester.pump();
            await complete(6);
            expect(tester.takeException(), isNull);
          }
          await finish(tester);
        },
      );
    }
    for (final position in ['top', 'bottom']) {
      testWidgets(
        'QuickLinks outside $position gap is vertical only $direction',
        (tester) async {
          for (final gap in [0.0, 6.0, 24.0]) {
            await pumpRow(
              tester,
              block({
                'show_arrows': true,
                'arrow_placement': 'outside',
                'arrow_position': position,
                'arrow_gap': gap,
              }),
              direction: direction,
            );
            await tester.pumpAndSettle();
            final viewport = tester.getRect(find.byType(ListView));
            final arrow = tester.getRect(next());
            expect(
              position == 'top'
                  ? viewport.top - arrow.bottom
                  : arrow.top - viewport.bottom,
              closeTo(gap, .01),
            );
            expect(
              tester.getSize(find.byKey(const ValueKey('link-0'))).width,
              100,
            );
            expect(tester.takeException(), isNull);
          }
          await finish(tester);
        },
      );
    }
  }
  for (final position in ['sides', 'top', 'bottom']) {
    for (final arrows in [true, false]) {
      testWidgets('QuickLinks inside/off ignores gap $position $arrows', (
        tester,
      ) async {
        Rect? before;
        for (final gap in [null, 0, 24]) {
          await pumpRow(
            tester,
            block({
              'show_arrows': arrows,
              'arrow_placement': arrows ? 'inside' : 'outside',
              'arrow_position': position,
              'arrow_gap': ?gap,
            }),
          );
          await tester.pumpAndSettle();
          final viewport = tester.getRect(find.byType(ListView));
          if (before != null) expect(viewport, before);
          before = viewport;
          expect(
            tester.getSize(find.byKey(const ValueKey('link-0'))).width,
            100,
          );
          expect(tester.takeException(), isNull);
        }
        await finish(tester);
      });
    }
  }

  for (final direction in TextDirection.values) {
    for (final iconSize in [22, 32]) {
      testWidgets(
        'outside edge rails retain four complete artworks and captions on resize $direction $iconSize',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final tapped = <String>[];
          final value = block({
            'columns': 4,
            'layout': 'carousel',
            'image_shape': 'square',
            'item_size': 112,
            'gap': 4,
            'content_scale': 120,
            'show_labels': true,
            'show_arrows': true,
            'arrow_size': iconSize,
            'arrow_placement': 'outside',
            'arrow_position': 'sides',
            'loop': false,
          }, count: 8);
          final rail = iconSize == 22 ? 32.0 : 36.0;
          for (final width in [320.0, 390.0, 430.0]) {
            tester.view.physicalSize = Size(width, 800);
            await tester.pumpWidget(
              ProviderScope(
                child: MaterialApp(
                  home: Directionality(
                    textDirection: direction,
                    child: Scaffold(
                      body: HomeBlockFrame(
                        block: value,
                        child: QuickLinksBlockWidget(
                          block: value,
                          onAction: (action) => tapped.add(action.value),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            await tester.pump();
            final viewport = tester.getRect(find.byType(ListView));
            expect(viewport.left, rail);
            expect(viewport.right, width - rail);
            for (final button in [previous(), next()]) {
              final rect = tester.getRect(button);
              expect(rect.width, rail);
              expect(rect.height, 48);
              expect(rect.overlaps(viewport), isFalse);
            }
            Future<void> completePage(int start) async {
              for (var i = start; i < start + 4; i++) {
                final image = find.byWidgetPredicate(
                  (widget) =>
                      widget is AppNetworkImage &&
                      widget.imageUrl == 'https://example.com/$i.webp',
                );
                final artwork = tester.getRect(image);
                final caption = tester.getRect(find.text('Link $i'));
                for (final rect in [artwork, caption]) {
                  expect(
                    rect.left,
                    greaterThanOrEqualTo(viewport.left - .01),
                    reason:
                        'width=$width item=$i artwork=$artwork caption=$caption offset=${offset(tester)}',
                  );
                  expect(
                    rect.right,
                    lessThanOrEqualTo(viewport.right + .01),
                    reason:
                        'width=$width item=$i artwork=$artwork caption=$caption offset=${offset(tester)}',
                  );
                  expect(rect.bottom, lessThanOrEqualTo(viewport.bottom + .01));
                }
                await tester.tap(image);
                expect(tapped.last, '$i');
              }
            }

            final controller = tester
                .widget<ListView>(find.byType(ListView))
                .controller!;
            if (controller.offset > 0) {
              await completePage(4);
              await tester.tap(previous());
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 400));
              await tester.pump();
            }
            await completePage(0);
            await tester.tap(next());
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            await tester.pump();
            await completePage(4);
            expect(
              controller.offset,
              closeTo(controller.position.maxScrollExtent, .01),
            );
            expect(tester.takeException(), isNull);
          }
          await finish(tester);
        },
      );
    }
  }
  testWidgets(
    'outside gutters fit configured columns after resize and autoplay uses actual slots',
    (tester) async {
      final value = block({
        'show_arrows': true,
        'arrow_placement': 'outside',
        'arrow_position': 'sides',
        'show_dots': true,
        'auto_play': true,
        'interval_ms': 2000,
        'loop': true,
      });
      await pumpRow(tester, value, width: 330);
      await tester.pump();
      expect(find.byKey(const ValueKey('quick-links-page-3')), findsNothing);
      await tester.pump(const Duration(milliseconds: 2001));
      await tester.pump(const Duration(milliseconds: 400));
      expect(offset(tester), closeTo(281, .01));
      await pumpRow(tester, value, width: 480);
      await tester.pump();
      expect(find.byKey(const ValueKey('quick-links-page-3')), findsNothing);
      expect(find.byKey(const ValueKey('quick-links-page-2')), findsOneWidget);
      final before = offset(tester);
      await tester.pump(const Duration(milliseconds: 2001));
      await tester.pump(const Duration(milliseconds: 400));
      expect(offset(tester), greaterThan(before));
      await finish(tester);
    },
  );
  for (final position in ['top', 'bottom']) {
    testWidgets('small artwork keeps complete inside $position hit targets', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final value = block({
        'columns': 4,
        'layout': 'carousel',
        'image_shape': 'square',
        'item_size': 48,
        'content_scale': 80,
        'show_labels': false,
        'show_arrows': true,
        'arrow_position': position,
        'arrow_placement': 'inside',
        'loop': false,
      }, count: 8);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: HomeBlockFrame(
                block: value,
                child: QuickLinksBlockWidget(block: value, onAction: (_) {}),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      final frame = tester.getRect(find.byType(HomeBlockFrame));
      final rect = tester.getRect(next());
      expect(rect.top, greaterThanOrEqualTo(frame.top));
      expect(rect.bottom, lessThanOrEqualTo(frame.bottom));
      await tester.tapAt(Offset(rect.center.dx, rect.top + 2));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(offset(tester), greaterThan(0));
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  }

  for (final placement in ['inside', 'outside']) {
    for (final position in ['sides', 'top', 'bottom']) {
      for (final direction in TextDirection.values) {
        testWidgets('arrow placement $placement $position $direction', (
          tester,
        ) async {
          final tapped = <int>[];
          await pumpRow(
            tester,
            block({
              'show_arrows': true,
              'arrow_position': position,
              'arrow_placement': placement,
              'loop': false,
              'show_dots': true,
            }),
            direction: direction,
            onTap: tapped.add,
          );
          await tester.pumpAndSettle();
          final viewport = tester.getRect(find.byType(ListView));
          final bounds = tester.getRect(find.byType(QuickLinksCarousel));
          for (final button in [previous(), next()]) {
            final rect = tester.getRect(button);
            expect(bounds.contains(rect.center), isTrue);
            if (placement == 'inside') {
              expect(viewport.contains(rect.center), isTrue);
            } else {
              expect(rect.overlaps(viewport), isFalse);
            }
          }
          expect(
            tester.getSize(find.byKey(const ValueKey('link-0'))).width,
            placement == 'outside' && position == 'sides'
                ? closeTo(236 / 3, .01)
                : 100,
          );
          await tester.tap(next());
          await tester.pumpAndSettle();
          expect(offset(tester), greaterThan(0));
          if (placement == 'outside' && position == 'sides') {
            // A narrower viewport must not skip shortcuts between pages.
            expect(offset(tester), lessThanOrEqualTo(viewport.width + 15));
          }
          expect(tapped, isEmpty);
          await finish(tester);
        });
      }
    }
  }

  for (final position in ['sides', 'top', 'bottom']) {
    for (final direction in TextDirection.values) {
      testWidgets(
        'real four-column caller at320 preserves canvas and edge taps $position $direction',
        (tester) async {
          tester.view.physicalSize = const Size(320, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final tapped = <String>[];
          final value = block({
            'columns': 4,
            'layout': 'carousel',
            'image_shape': 'square',
            'item_size': 112,
            'gap': 0,
            'show_labels': false,
            'show_arrows': true,
            'arrow_position': position,
            'loop': false,
          }, count: 8);
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                home: Directionality(
                  textDirection: direction,
                  child: Scaffold(
                    body: HomeBlockFrame(
                      block: value,
                      child: QuickLinksBlockWidget(
                        block: value,
                        onAction: (action) => tapped.add(action.value),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          // Images may keep a loading shimmer active; geometry is already fixed.
          await tester.pump();
          final viewport = tester.getRect(find.byType(ListView));
          expect(viewport.left, 16);
          expect(viewport.width, 288);
          expect(tester.getSize(find.byType(QuickLinksCarousel)).width, 320);
          Finder image(int index) => find.byWidgetPredicate(
            (widget) =>
                widget is AppNetworkImage &&
                widget.imageUrl == 'https://example.com/$index.webp',
          );
          Finder card(int index) => find
              .ancestor(of: image(index), matching: find.byType(InkWell))
              .first;
          final canvas = 112 * (320 / 390).clamp(.84, 1.18);
          for (var i = 0; i < 4; i++) {
            final rect = tester.getRect(card(i));
            expect(rect.width, 72);
            expect(
              rect.center.dx,
              closeTo(
                direction == TextDirection.ltr ? 52 + i * 72 : 268 - i * 72,
                .01,
              ),
            );
            expect(tester.getSize(image(i)), Size(canvas, canvas));
          }
          expect(tester.getSize(next()).width, greaterThanOrEqualTo(48));
          expect(tester.getSize(previous()).height, greaterThanOrEqualTo(48));
          if (position == 'sides') {
            final leftArrow = direction == TextDirection.ltr
                ? previous()
                : next();
            final rightArrow = direction == TextDirection.ltr
                ? next()
                : previous();
            expect(tester.getRect(leftArrow).left, 0);
            expect(tester.getRect(rightArrow).right, 320);
          }
          await tester.tapAt(tester.getCenter(card(0)));
          await tester.tapAt(tester.getCenter(card(3)));
          expect(tapped, ['0', '3']);
          await tester.tap(next());
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump();
          expect(offset(tester), 288);
          expect(tester.widget<IconButton>(next()).onPressed, isNull);
          await finish(tester);
        },
      );
    }
  }

  test('arrow position accepts known values and falls back safely', () {
    for (final position in ['sides', 'top', 'bottom']) {
      expect(block({'arrow_position': position}).arrowPosition, position);
    }
    for (final invalid in ['unknown', '', 1, null]) {
      expect(block({'arrow_position': invalid}).arrowPosition, 'sides');
    }
  });
  for (final position in ['sides', 'top', 'bottom']) {
    for (final direction in TextDirection.values) {
      testWidgets(
        'position $position preserves link canvas, taps and dots $direction',
        (tester) async {
          final tapped = <int>[];
          await pumpRow(
            tester,
            block({
              'show_arrows': true,
              'arrow_position': position,
              'show_dots': true,
              'loop': false,
            }),
            direction: direction,
            onTap: tapped.add,
          );
          final viewport = tester.getRect(find.byType(ListView));
          expect(viewport.size, const Size(330, 120));
          expect(
            tester.getSize(find.byKey(const ValueKey('link-0'))),
            const Size(100, 120),
          );
          for (final finder in [previous(), next()]) {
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
              logical * (direction == TextDirection.rtl ? -1 : 1),
            );
          }
          if (position == 'sides') {
            expect(
              direction == TextDirection.ltr
                  ? tester.getCenter(previous()).dx <
                        tester.getCenter(next()).dx
                  : tester.getCenter(previous()).dx >
                        tester.getCenter(next()).dx,
              isTrue,
            );
          }
          final dot = find.byKey(const ValueKey('quick-links-page-0'));
          expect(
            tester.getTopLeft(dot).dy,
            greaterThanOrEqualTo(viewport.bottom),
          );
          expect(
            tester.getTopLeft(dot).dy,
            greaterThanOrEqualTo(tester.getBottomLeft(next()).dy),
          );
          expect(tester.widget<IconButton>(previous()).onPressed, isNull);
          await tester.tap(find.byKey(const ValueKey('link-0')));
          expect(tapped, [0]);
          await tester.tap(next());
          await tester.pumpAndSettle();
          expect(offset(tester), closeTo(345, .01));
          expect(tester.widget<IconButton>(previous()).onPressed, isNotNull);
          await tester.tap(find.byKey(const ValueKey('quick-links-page-2')));
          await tester.pumpAndSettle();
          expect(tester.widget<IconButton>(next()).onPressed, isNull);
          await finish(tester);
        },
      );
    }
    testWidgets('position $position hides arrows when off or no overflow', (
      tester,
    ) async {
      await pumpRow(
        tester,
        block({
          'show_arrows': false,
          'show_dots': true,
          'arrow_position': position,
        }),
      );
      expect(next(), findsNothing);
      expect(tester.getSize(find.byType(ListView)), const Size(330, 120));
      expect(find.byKey(const ValueKey('quick-links-page-0')), findsOneWidget);
      await pumpRow(
        tester,
        block({
          'show_arrows': true,
          'show_dots': true,
          'arrow_position': position,
        }, count: 3),
      );
      expect(find.byType(IconButton), findsNothing);
      expect(tester.getSize(find.byType(ListView)), const Size(330, 120));
      await finish(tester);
    });
  }

  test('legacy settings keep manual scrolling and no controls', () {
    final value = block({});
    expect(value.showArrows, false);
    expect(value.arrowPosition, 'sides');
    expect(value.showDots, false);
    expect(value.autoPlay, false);
    expect(value.loop, true);
    expect(value.intervalMilliseconds, 4500);
  });

  test('navigation settings parse with bounded values and safe style', () {
    final value = block({
      'show_arrows': '1',
      'show_dots': true,
      'auto_play': true,
      'arrow_style': 'unknown',
      'arrow_size': 32,
      'interval_ms': 2000,
      'loop': false,
      'arrow_color': '#123456',
      'arrow_background': '#abcdef',
    });
    expect(value.showArrows, true);
    expect(value.showDots, true);
    expect(value.autoPlay, true);
    expect(value.loop, false);
    expect(value.arrowStyle, 'circle');
    expect(value.arrowSize, 32);
    expect(value.intervalMilliseconds, 2000);
    expect(value.arrowColor, '#123456');
    expect(() => block({'arrow_size': 99}), throwsFormatException);
    expect(() => block({'interval_ms': 1}), throwsFormatException);
  });

  for (final direction in TextDirection.values) {
    testWidgets(
      'arrows advance full visible group and clamp at ends $direction',
      (tester) async {
        await pumpRow(
          tester,
          block({'show_arrows': true, 'loop': false}),
          direction: direction,
        );
        expect(tester.widget<IconButton>(previous()).onPressed, isNull);
        // Flutter mirrors these directional glyphs in RTL; do not flip them twice.
        expect(
          (tester.widget<IconButton>(next()).icon as Icon).icon,
          Icons.chevron_right,
        );
        await tester.tap(next());
        await tester.pumpAndSettle();
        expect(offset(tester), closeTo(345, .01));
        await tester.tap(next());
        await tester.pumpAndSettle();
        expect(offset(tester), closeTo(460, .01));
        expect(tester.widget<IconButton>(next()).onPressed, isNull);
        await tester.tap(previous());
        await tester.pumpAndSettle();
        expect(offset(tester), closeTo(115, .01));
        expect(tester.widget<IconButton>(previous()).onPressed, isNotNull);
        await finish(tester);
      },
    );
  }

  testWidgets(
    'controls do not shrink or intercept link taps; loop returns to start',
    (tester) async {
      final tapped = <int>[];
      await pumpRow(
        tester,
        block({'show_arrows': true, 'loop': true}, count: 4),
        onTap: tapped.add,
      );
      expect(tester.getSize(find.byKey(const ValueKey('link-0'))).width, 100);
      await tester.tap(find.byKey(const ValueKey('link-0')));
      expect(tapped, [0]);
      await tester.tap(next());
      await tester.pumpAndSettle();
      expect(offset(tester), closeTo(115, .01));
      await tester.tap(next());
      await tester.pumpAndSettle();
      expect(offset(tester), 0);
      await finish(tester);
    },
  );

  testWidgets(
    'page dots jump to last group, styles and icon size are applied',
    (tester) async {
      await pumpRow(
        tester,
        block({
          'show_arrows': true,
          'show_dots': true,
          'arrow_style': 'rounded',
          'arrow_size': 30,
        }),
      );
      final arrow = tester.widget<IconButton>(next());
      expect(arrow.iconSize, 30);
      expect(arrow.style!.shape!.resolve({}), isA<RoundedRectangleBorder>());
      await tester.tap(find.byKey(const ValueKey('quick-links-page-2')));
      await tester.pumpAndSettle();
      expect(offset(tester), closeTo(460, .01));
      await finish(tester);
    },
  );

  testWidgets('no controls or automatic movement for one full group', (
    tester,
  ) async {
    await pumpRow(
      tester,
      block({
        'show_arrows': true,
        'show_dots': true,
        'auto_play': true,
      }, count: 3),
    );
    expect(next(), findsNothing);
    expect(find.byType(IconButton), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    expect(offset(tester), 0);
    await finish(tester);
  });

  testWidgets('automatic movement respects interval and disable setting', (
    tester,
  ) async {
    await pumpRow(tester, block({'auto_play': true, 'interval_ms': 2000}));
    await tester.pump(const Duration(milliseconds: 1999));
    expect(offset(tester), 0);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 400));
    expect(offset(tester), closeTo(345, .01));
    await pumpRow(tester, block({'auto_play': false}));
    await tester.pump(const Duration(seconds: 10));
    expect(offset(tester), closeTo(345, .01));
    await finish(tester);
  });

  testWidgets(
    'touch pauses auto scroll and grants a full interval after release',
    (tester) async {
      await pumpRow(tester, block({'auto_play': true, 'interval_ms': 2000}));
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('link-0'))),
      );
      await tester.pump(const Duration(seconds: 5));
      expect(offset(tester), 0);
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 1999));
      expect(offset(tester), 0);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 400));
      expect(offset(tester), closeTo(345, .01));
      await finish(tester);
    },
  );

  testWidgets(
    'auto scroll stops in background and resumes without duplicate timers',
    (tester) async {
      await pumpRow(tester, block({'auto_play': true, 'interval_ms': 2000}));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 10));
      expect(offset(tester), 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 400));
      expect(offset(tester), closeTo(345, .01));
      await finish(tester);
    },
  );

  testWidgets(
    'reduced motion stops autoplay; arrow navigation still works instantly',
    (tester) async {
      await pumpRow(
        tester,
        block({'auto_play': true, 'show_arrows': true}),
        reducedMotion: true,
      );
      await tester.pump(const Duration(seconds: 10));
      expect(offset(tester), 0);
      await tester.tap(next());
      await tester.pump();
      expect(offset(tester), closeTo(345, .01));
      await finish(tester);
    },
  );

  testWidgets('offscreen row does not auto scroll', (tester) async {
    await pumpRow(tester, block({'auto_play': true}), offscreen: true);
    await tester.pump(const Duration(seconds: 10));
    expect(offset(tester), 0);
    await finish(tester);
  });

  testWidgets('short hex colors expand correctly for arrows and background', (
    tester,
  ) async {
    await pumpRow(
      tester,
      block({
        'show_arrows': true,
        'arrow_color': '#123',
        'arrow_background': '#fff',
      }),
    );
    final arrow = tester.widget<IconButton>(next());
    expect(arrow.color, const Color(0xFF112233));
    expect(arrow.style!.backgroundColor!.resolve({}), Colors.white);
    await finish(tester);
  });

  testWidgets('autoplay without loop stops at last group', (tester) async {
    await pumpRow(
      tester,
      block({'auto_play': true, 'interval_ms': 2000, 'loop': false}, count: 4),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 400));
    expect(offset(tester), closeTo(115, .01));
    await tester.pump(const Duration(seconds: 20));
    expect(offset(tester), closeTo(115, .01));
    await finish(tester);
  });
}
