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

// Full non-white source bounds, including baked caption, from four normalized
// 640px opaque-white masters. Carrier SHA a1c60fc0...f81c89 before flattening.
const _inkBounds = <Rect>[
  Rect.fromLTRB(95, 43, 545, 629),
  Rect.fromLTRB(95, 92, 545, 629),
  Rect.fromLTRB(95, 100, 545, 629),
  Rect.fromLTRB(95, 100, 545, 630),
];

Rect _sourceRect(Rect canvas, Rect source) => Rect.fromLTRB(
  canvas.left + source.left * canvas.width / 640,
  canvas.top + source.top * canvas.height / 640,
  canvas.left + source.right * canvas.width / 640,
  canvas.top + source.bottom * canvas.height / 640,
);

void main() {
  for (final direction in TextDirection.values) {
    for (final width in [320.0, 360.0, 390.0, 430.0]) {
      testWidgets(
        'same requested canvas in four row and three grid at $width $direction',
        (tester) async {
          final scale = (width / 390).clamp(.84, 1.18);
          final canvas = 112 * scale;
          for (final layout in ['carousel', 'grid']) {
            final actions = <String>[];
            await _pump(
              tester,
              _block(
                count: layout == 'grid' ? 6 : 4,
                columns: layout == 'grid' ? 3 : 4,
                layout: layout,
                itemSize: 112,
                contentScale: 1,
                gap: layout == 'grid' ? 10 : 0,
              ),
              width: width,
              direction: direction,
              onAction: (action) => actions.add(action.value),
            );
            final count = layout == 'grid' ? 6 : 4;
            final slots = <Rect>[];
            for (var i = 1; i <= count; i++) {
              final image = tester.getRect(_image(i));
              final card = tester.getRect(_card(i));
              final clipFinder = find
                  .ancestor(of: _image(i), matching: find.byType(ClipRect))
                  .first;
              final clip = tester.getRect(clipFinder);
              expect(image.width, closeTo(canvas, .01));
              expect(image.height, closeTo(canvas, .01));
              expect(clip.width, lessThanOrEqualTo(card.width + .01));
              expect(
                tester.widget<ClipRect>(clipFinder).clipBehavior,
                Clip.hardEdge,
              );
              expect(image.top, closeTo(clip.top, .01));
              expect(
                image.bottom,
                closeTo(clip.bottom, .01),
                reason: 'full caption height remains visible',
              );
              final ink = _sourceRect(image, _inkBounds[(i - 1) % 4]);
              expect(ink.left, greaterThanOrEqualTo(clip.left - .01));
              expect(
                ink.right,
                lessThanOrEqualTo(clip.right + .01),
                reason:
                    'actual carrier/photo and caption fit, not only the circle',
              );
              expect(ink.top, greaterThanOrEqualTo(clip.top - .01));
              expect(ink.bottom, lessThanOrEqualTo(clip.bottom + .01));
              expect(
                image.width * 450 / 640,
                closeTo(112 * scale * 450 / 640, .01),
              );
              for (final previous in slots) {
                expect(
                  card.overlaps(previous),
                  false,
                  reason: 'touch slots never overlap',
                );
              }
              slots.add(card);
              for (final point in [
                card.center,
                Offset(card.left + .1, card.center.dy),
                Offset(card.right - .1, card.center.dy),
              ]) {
                await tester.tapAt(point);
                await tester.pump();
                expect(
                  actions.last,
                  '$i',
                  reason:
                      'full slot and its edges route only to their own action',
                );
              }
            }
            if (layout == 'carousel') {
              final position = tester
                  .state<ScrollableState>(find.byType(Scrollable))
                  .position;
              expect(position.maxScrollExtent, closeTo(0, .01));
              final row = tester.getRect(find.byType(ListView));
              for (final card in slots) {
                expect(card.left, greaterThanOrEqualTo(row.left - .01));
                expect(card.right, lessThanOrEqualTo(row.right + .01));
              }
            } else {
              expect(slots[3].top, greaterThanOrEqualTo(slots[0].bottom));
            }
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
  }
  testWidgets(
    'artwork zoom changes canvas height but never its hit-slot width',
    (tester) async {
      await _pump(
        tester,
        _block(count: 4, itemSize: 112, gap: 0, contentScale: .8),
      );
      final slot = tester.getRect(_card(1));
      expect(tester.getSize(_image(1)).width, closeTo(112 * .8, .01));
      await _pump(
        tester,
        _block(count: 4, itemSize: 112, gap: 0, contentScale: 1.2),
      );
      expect(tester.getSize(_image(1)).width, closeTo(112 * 1.2, .01));
      expect(tester.getRect(_card(1)).width, slot.width);
      expect(tester.getRect(_card(1)).height, greaterThanOrEqualTo(112 * 1.2));
      expect(tester.takeException(), isNull);
    },
  );
  for (final shape in ['circle', 'rounded']) {
    testWidgets('$shape keeps column-capped image behavior', (tester) async {
      await _pump(
        tester,
        _block(
          count: 4,
          itemSize: 112,
          gap: 0,
          contentScale: 1.2,
          imageShape: shape,
        ),
      );
      expect(tester.getSize(_image(1)).width, closeTo((390 - 32) / 4, .01));
      expect(tester.getSize(_image(1)).height, closeTo((390 - 32) / 4, .01));
      expect(tester.takeException(), isNull);
    });
  }
}
