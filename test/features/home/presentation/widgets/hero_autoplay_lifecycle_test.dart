import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';

HeroSliderBlock _block({bool autoplay = true, int count = 3}) =>
    HeroSliderBlock(
      id: 'hero-motion',
      enabled: true,
      items: List.generate(
        count,
        (index) => HeroSlide(
          id: 'slide-$index',
          imageUrl: '',
          title: 'Slide $index',
          subtitle: null,
          buttonLabel: null,
          buttonPosition: 'end',
          action: null,
        ),
      ),
      aspectRatio: 2,
      autoPlay: autoplay,
      intervalMilliseconds: 2000,
      borderRadius: 12,
      horizontalPadding: 16,
      imageFit: 'cover',
      overlayPosition: 'start',
      overlayStrength: 0,
      textColor: '#FFFFFF',
      showIndicators: true,
      indicatorStyle: 'pill',
      indicatorPosition: 'below',
    );

Future<void> _pumpHero(
  WidgetTester tester, {
  bool reducedMotion = false,
  bool tickerEnabled = true,
  bool autoplay = true,
  int count = 3,
  bool offscreen = false,
  ScrollController? scroll,
  GlobalKey<NavigatorState>? navigator,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: navigator,
      home: Scaffold(
        body: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: reducedMotion),
            child: TickerMode(
              enabled: tickerEnabled,
              child: SingleChildScrollView(
                controller: scroll,
                child: Column(
                  children: [
                    if (offscreen) const SizedBox(height: 2000),
                    SizedBox(
                      width: 320,
                      child: HeroSliderBlockWidget(
                        key: const ValueKey('hero-motion'),
                        block: _block(autoplay: autoplay, count: count),
                        onAction: (_) {},
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

PageController _controller(WidgetTester tester) => tester
    .widget<PageView>(find.byType(PageView, skipOffstage: false))
    .controller!;

Future<void> _advance(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 2));
  await tester.pump(const Duration(milliseconds: 450));
}

Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pump(const Duration(seconds: 5));
  expect(tester.takeException(), isNull);
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });
  testWidgets('Hero still advances only after the configured interval', (
    tester,
  ) async {
    await _pumpHero(tester);
    expect(_controller(tester).page, 0);
    await tester.pump(const Duration(milliseconds: 1999));
    expect(_controller(tester).page, 0);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 450));
    expect(_controller(tester).page, 1);
    await _finish(tester);
  });

  testWidgets('Hero reduced motion disables autoplay but preserves swiping', (
    tester,
  ) async {
    await _pumpHero(tester, reducedMotion: true);
    await _advance(tester);
    expect(_controller(tester).page, 0);
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(_controller(tester).page, 1);
    await _finish(tester);
  });

  testWidgets('Hero reacts to a changed reduced-motion preference', (
    tester,
  ) async {
    await _pumpHero(tester);
    final controller = _controller(tester);
    await tester.pump(const Duration(seconds: 1));
    await _pumpHero(tester, reducedMotion: true);
    await _advance(tester);
    expect(controller.page, 0);
    await _pumpHero(tester);
    expect(_controller(tester), same(controller));
    await tester.pump(const Duration(milliseconds: 1999));
    expect(controller.page, 0);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 450));
    expect(controller.page, 1);
    await _finish(tester);
  });

  testWidgets('Hero pauses in background and resumes with one full interval', (
    tester,
  ) async {
    await _pumpHero(tester);
    final controller = _controller(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await _advance(tester);
    expect(controller.page, 0);
    expect(controller.position.isScrollingNotifier.value, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 1999));
    expect(controller.page, 0);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 450));
    expect(controller.page, 1);
    await _finish(tester);
  });

  testWidgets('Hero mounted while inactive waits for resumed lifecycle', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await _pumpHero(tester);
    await _advance(tester);
    expect(_controller(tester).page, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _advance(tester);
    expect(_controller(tester).page, 1);
    await _finish(tester);
  });

  testWidgets(
    'Hero stays still beneath a non-opaque route and resumes on back',
    (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      await _pumpHero(tester, navigator: navigator);
      final controller = _controller(tester);
      unawaited(
        navigator.currentState!.push<void>(
          PageRouteBuilder<void>(
            opaque: false,
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            pageBuilder: (_, _, _) => const Center(child: Text('Covered')),
          ),
        ),
      );
      await tester.pump();
      await _advance(tester);
      expect(controller.page, 0);
      navigator.currentState!.pop();
      await tester.pump();
      await _advance(tester);
      expect(controller.page, 1);
      await _finish(tester);
    },
  );

  testWidgets('Hero respects disabled tab tickers and resumes when selected', (
    tester,
  ) async {
    await _pumpHero(tester, tickerEnabled: false);
    final controller = _controller(tester);
    await _advance(tester);
    expect(controller.page, 0);
    expect(controller.position.isScrollingNotifier.value, isFalse);
    await _pumpHero(tester);
    await _advance(tester);
    expect(controller.page, 1);
    await _finish(tester);
  });

  testWidgets('Hero offscreen does not autoplay until it enters the viewport', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await _pumpHero(tester, offscreen: true, scroll: scroll);
    await _advance(tester);
    expect(_controller(tester).page, 0);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    await _advance(tester);
    expect(_controller(tester).page, 1);
    await _finish(tester);
  });

  for (final config in [(false, 3), (true, 1)]) {
    testWidgets('Hero disabled or single-slide stays still $config', (
      tester,
    ) async {
      await _pumpHero(tester, autoplay: config.$1, count: config.$2);
      await _advance(tester);
      expect(_controller(tester).page, 0);
      await _finish(tester);
    });
  }
}
