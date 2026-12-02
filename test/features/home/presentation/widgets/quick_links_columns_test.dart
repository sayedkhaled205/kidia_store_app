import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_frame.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';

QuickLinksBlock _block({
  int columns = 4,
  int count = 6,
  String layout = 'carousel',
  double itemSize = 112,
  double gap = 10,
  bool labels = false,
  double contentScale = 1,
  String imageShape = 'square',
}) => QuickLinksBlock(
  id: 'links',
  presentation: HomeBlockPresentation(contentScale: contentScale),
  enabled: true,
  title: null,
  subtitle: null,
  layout: layout,
  columns: columns,
  imageShape: imageShape,
  itemSize: itemSize,
  gap: gap,
  showLabels: labels,
  labelColor: '#111111',
  labelSize: 13,
  items: List.generate(
    count,
    (index) => QuickLinkItem(
      id: '${index + 1}',
      imageUrl: 'https://images.example/link-${index + 1}.webp',
      label: 'Link ${index + 1}',
      subtitle: null,
      action: HomeAction(type: 'category', value: '${index + 1}'),
    ),
  ),
);

Finder _image(int number) => find.byWidgetPredicate(
  (widget) =>
      widget is AppNetworkImage &&
      widget.imageUrl == 'https://images.example/link-$number.webp',
);

Finder _card(int number) =>
    find.ancestor(of: _image(number), matching: find.byType(InkWell)).first;

Future<void> _pump(
  WidgetTester tester,
  QuickLinksBlock block, {
  double width = 390,
  double? contentWidth,
  TextDirection direction = TextDirection.ltr,
  ValueChanged<HomeAction>? onAction,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Directionality(
            textDirection: direction,
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: contentWidth ?? width,
                child: HomeBlockFrame(
                  block: block,
                  child: QuickLinksBlockWidget(
                    block: block,
                    onAction: onAction ?? (_) {},
                  ),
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

void main() {
  for (final direction in TextDirection.values) {
    for (final width in [320.0, 390.0, 430.0]) {
      testWidgets('four full touch cards at118percent $direction $width', (
        tester,
      ) async {
        await _pump(
          tester,
          _block(count: 4, gap: 4, contentScale: 1),
          width: width,
          direction: direction,
        );
        final base = tester.getSize(_image(1)).width;
        await _pump(
          tester,
          _block(count: 4, gap: 4, contentScale: 1.18),
          width: width,
          direction: direction,
        );
        final viewport = tester.getRect(find.byType(ListView));
        for (var i = 1; i <= 4; i++) {
          final card = tester.getRect(_card(i));
          final image = tester.getRect(_image(i));
          final screenScale = (width / 390).clamp(.84, 1.18);
          expect(card.width, closeTo((width - 32 - 12 * screenScale) / 4, .01));
          expect(card.left, greaterThanOrEqualTo(viewport.left - .01));
          expect(card.right, lessThanOrEqualTo(viewport.right + .01));
          expect(image.width, closeTo(base * 1.18, .01));
          expect(image.height, closeTo(image.width, .01));
          expect(card.height, greaterThanOrEqualTo(image.height));
          expect(_card(i).hitTestable(), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('scaled grid preserves full image height between rows', (
    tester,
  ) async {
    await _pump(
      tester,
      _block(layout: 'grid', columns: 3, contentScale: 1.18, gap: 4),
    );
    final first = tester.getRect(_image(1));
    final nextRow = tester.getRect(_image(4));
    expect(first.height, closeTo(112 * 1.18, .01));
    expect(nextRow.top, greaterThanOrEqualTo(first.bottom + 4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('scale can still shrink square artwork', (tester) async {
    await _pump(tester, _block(contentScale: .8));
    expect(tester.getSize(_image(1)).width, closeTo(112 * .8, .01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('non-square images retain existing scale behavior', (
    tester,
  ) async {
    await _pump(
      tester,
      _block(itemSize: 48, imageShape: 'circle', contentScale: 1.2),
    );
    expect(tester.getSize(_image(1)).width, closeTo(48 * 1.2, .01));
    expect(tester.takeException(), isNull);
  });

  for (final direction in TextDirection.values) {
    for (final columns in [2, 3, 4, 5, 6]) {
      final widths = columns == 4
          ? [320.0, 360.0, 390.0, 430.0]
          : [320.0, 430.0];
      for (final width in widths) {
        testWidgets(
          'carousel fits $columns columns at $width ${direction.name}',
          (tester) async {
            final block = _block(columns: columns, count: 8);
            await _pump(tester, block, width: width, direction: direction);
            final viewport = tester.getRect(find.byType(ListView));
            final scale = (width / 390).clamp(0.84, 1.18);
            final expectedSlot =
                (width - 32 - (columns - 1) * 10 * scale) / columns;
            for (var index = 1; index <= columns; index++) {
              final card = tester.getRect(_card(index));
              final image = tester.getRect(_image(index));
              expect(card.width, closeTo(expectedSlot, 0.01));
              expect(card.left, greaterThanOrEqualTo(viewport.left - 0.01));
              expect(card.right, lessThanOrEqualTo(viewport.right + 0.01));
              expect(image.width, closeTo(112 * scale, 0.01));
              final clip = tester.getRect(
                find
                    .ancestor(
                      of: _image(index),
                      matching: find.byType(ClipRect),
                    )
                    .first,
              );
              expect(clip.width, lessThanOrEqualTo(card.width + .01));
              expect(image.width, closeTo(image.height, 0.01));
            }
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
    testWidgets('four shortcuts need no scrolling in ${direction.name}', (
      tester,
    ) async {
      await _pump(tester, _block(count: 4), direction: direction);
      final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
      expect(scrollable.position.maxScrollExtent, closeTo(0, 0.01));
      expect(_card(4).hitTestable(), findsOneWidget);
      expect(find.text('Link 4'), findsNothing);
      expect(tester.takeException(), isNull);
    });
    testWidgets(
      'six links scroll and preserve taps and labels in ${direction.name}',
      (tester) async {
        HomeAction? selected;
        await _pump(
          tester,
          _block(labels: true),
          direction: direction,
          onAction: (action) => selected = action,
        );
        expect(find.text('Link 1'), findsOneWidget);
        await tester.drag(
          find.byType(ListView),
          Offset(direction == TextDirection.ltr ? -400 : 400, 0),
        );
        // Network-image placeholders animate independently of the row's scroll.
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(_card(6).hitTestable(), findsOneWidget);
        await tester.tap(_card(6));
        expect(selected?.type, 'category');
        expect(selected?.value, '6');
        expect(tester.widget<AppNetworkImage>(_image(6)).fit, BoxFit.cover);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('small artwork keeps its configured size inside four slots', (
    tester,
  ) async {
    await _pump(tester, _block(itemSize: 48));
    expect(tester.getSize(_image(1)).width, 48);
    expect(tester.getSize(_card(1)).width, closeTo(82, 0.01));
  });

  testWidgets(
    'fewer links use available columns and an empty row remains safe',
    (tester) async {
      await _pump(tester, _block(columns: 6, count: 3));
      expect(
        tester.getSize(_card(1)).width,
        closeTo((390 - 32 - 20) / 3, 0.01),
      );
      await _pump(tester, _block(count: 0));
      expect(find.byType(AppNetworkImage), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('large gaps stay bounded in an inset row', (tester) async {
    await _pump(
      tester,
      _block(columns: 6, gap: 32),
      width: 430,
      contentWidth: 200,
    );
    final viewport = tester.getRect(find.byType(ListView));
    expect(
      tester.getRect(_card(6)).right,
      lessThanOrEqualTo(viewport.right + 0.01),
    );
    expect(tester.getSize(_image(1)).width, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('grid touch sizing and wrapping remain unchanged', (
    tester,
  ) async {
    await _pump(tester, _block(layout: 'grid'));
    expect(find.byType(ListView), findsNothing);
    final grid = tester.widget<GridView>(find.byType(GridView));
    expect(
      (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount,
      4,
    );
    expect(tester.getSize(_image(1)).width, closeTo(112, 0.01));
    expect(
      tester.getTopLeft(_image(5)).dy,
      greaterThan(tester.getTopLeft(_image(1)).dy),
    );
    expect(tester.takeException(), isNull);
  });
}
