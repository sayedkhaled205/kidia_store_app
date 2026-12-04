import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
                    width: 330,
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
  test('legacy settings keep manual scrolling and no controls', () {
    final value = block({});
    expect(value.showArrows, false);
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
      expect((tester.widget<IconButton>(next()).icon as Icon).icon, Icons.chevron_right);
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

  testWidgets('short hex colors expand correctly for arrows and background', (tester) async {
    await pumpRow(tester, block({'show_arrows': true, 'arrow_color': '#123', 'arrow_background': '#fff'}));
    final arrow = tester.widget<IconButton>(next());
    expect(arrow.color, const Color(0xFF112233));
    expect(arrow.style!.backgroundColor!.resolve({}), Colors.white);
    await finish(tester);
  });

  testWidgets('autoplay without loop stops at last group', (tester) async {
    await pumpRow(tester, block({'auto_play': true, 'interval_ms': 2000, 'loop': false}, count: 4));
    await tester.pump(const Duration(seconds: 2)); await tester.pump(const Duration(milliseconds: 400));
    expect(offset(tester), closeTo(115, .01));
    await tester.pump(const Duration(seconds: 20)); expect(offset(tester), closeTo(115, .01));
    await finish(tester);
  });
}
