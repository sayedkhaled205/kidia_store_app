import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_size_sheet.dart';

void main() {
  for (final colors in [false, true]) {
    testWidgets(
      '${colors ? 'color panel' : 'size sheet'} toggles multiple choices and applies a draft',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final taxonomy = colors ? 'pa_color' : 'pa_size';
        final options = [
          for (final label
              in colors
                  ? ['Red', 'Blue', 'Green']
                  : ['Small', 'Medium', 'Large'])
            CatalogSizeOption(
              taxonomy: taxonomy,
              term: label.toLowerCase(),
              label: label,
            ),
        ];
        var filters = const CatalogProductFilters(onSaleOnly: true);
        var applied = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Align(
                  alignment: Alignment.topCenter,
                  heightFactor: 1,
                  child: TextButton(
                    child: const Text('Open'),
                    onPressed: () async {
                      final selection = await CatalogSizeSheet.show(
                        context,
                        options: options,
                        selectedFilters: filters,
                        colors: colors,
                        belowToolbar: colors,
                      );
                      if (selection != null) {
                        applied++;
                        filters = colors
                            ? filters.withOptions(colors: selection.options)
                            : filters.withOptions(sizes: selection.options);
                      }
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        final prefix = colors ? 'catalog-color' : 'catalog-size';
        Finder chip(int index) =>
            find.byKey(Key('$prefix-$taxonomy-${options[index].term}'));
        bool selected(int index) =>
            tester.widget<FilterChip>(chip(index)).selected;
        Future<void> open() async {
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
        }

        await open();
        final chipTheme = Theme.of(tester.element(chip(0)));
        final buttonTheme = Theme.of(
          tester.element(find.byKey(Key('$prefix-apply'))),
        );
        expect(buttonTheme.splashFactory, isNot(NoSplash.splashFactory));
        if (colors) {
          expect(chipTheme.splashFactory, buttonTheme.splashFactory);
        } else {
          expect(chipTheme.splashFactory, NoSplash.splashFactory);
          expect(chipTheme.highlightColor, Colors.transparent);
          expect(chipTheme.focusColor, buttonTheme.focusColor);
          final focus = Focus.of(tester.element(find.text('Small')));
          focus.requestFocus();
          await tester.pumpAndSettle();
          expect(focus.hasFocus, isTrue);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pump();
          expect(selected(0), isTrue);
          expect(focus.hasFocus, isTrue);
          expect(
            tester.getSemantics(chip(0)),
            isSemantics(isSelected: true, hasTapAction: true),
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pump();
          expect(selected(0), isFalse);
          expect(applied, 0);
        }
        final unselected = tester.widget<FilterChip>(chip(0));
        final initialBounds = tester.getRect(chip(0));
        await tester.tap(chip(0));
        await tester.pump();
        final chosen = tester.widget<FilterChip>(chip(0));
        final before = unselected.shape!.copyWith(side: unselected.side);
        final after = chosen.shape!.copyWith(side: chosen.side);
        expect(before.side, isNot(after.side));
        expect(ShapeBorder.lerp(before, after, 0.1), after);
        expect(ShapeBorder.lerp(after, before, 0.1), before);
        expect(tester.getRect(chip(0)), initialBounds);
        // Verify the actual outer Material stroke on its first animation
        // tick, including the point where an implicit tween would lag.
        await tester.pump(const Duration(milliseconds: 16));
        final surface = tester.widget<PhysicalShape>(
          find.descendant(of: chip(0), matching: find.byType(PhysicalShape)),
        );
        expect((surface.clipper as ShapeBorderClipper).shape, after);
        expect(tester.getRect(chip(0)), initialBounds);
        await tester.tap(chip(1));
        await tester.pump();
        expect(selected(0), true);
        expect(selected(1), true);
        expect(applied, 0);
        await tester.tap(chip(0));
        await tester.pump();
        expect(selected(0), false);
        expect(selected(1), true);
        await tester.tap(chip(2));
        await tester.pump();
        expect(
          tester.getRect(find.byKey(Key('$prefix-apply'))).bottom -
              tester.getRect(chip(0)).top,
          lessThan(200),
        );
        await tester.tap(find.byKey(Key('$prefix-apply')));
        await tester.pumpAndSettle();
        expect(applied, 1);
        expect((colors ? filters.colors : filters.sizes).length, 2);
        expect(filters.onSaleOnly, true);
        await open();
        expect(selected(1), true);
        expect(selected(2), true);
        await tester.tap(find.byKey(Key('$prefix-reset')));
        await tester.pump();
        expect(selected(1), false);
        expect((colors ? filters.colors : filters.sizes).length, 2);
        // Closing the panel discards edits, including a reset that was not applied.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(applied, 1);
        await open();
        expect(selected(1), true);
        await tester.tap(find.byKey(Key('$prefix-reset')));
        await tester.tap(find.byKey(Key('$prefix-apply')));
        await tester.pumpAndSettle();
        expect((colors ? filters.colors : filters.sizes), isEmpty);
        expect(filters.onSaleOnly, true);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
