import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/app/footer_navigation_icon.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';

void main() {
  const teal = Color(0xFF256B73);
  const yellow = Color(0xFFFFC21A);
  const inactive = Color(0xFF6B7280);

  testWidgets('visible tab artwork aligns in both directions and states', (
    tester,
  ) async {
    // Measure the actual Material font, not the test runner's square glyphs.
    await tester.runAsync(() async {
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    });
    const tabs = {
      'home': (Icons.home_outlined, Icons.home_rounded),
      'categories': (Icons.grid_view_outlined, Icons.grid_view_rounded),
      'sale': (
        Icons.local_fire_department_outlined,
        Icons.local_fire_department_rounded,
      ),
      'wishlist': (Icons.favorite_border_rounded, Icons.favorite_rounded),
      'account': (Icons.person_outline_rounded, Icons.person_rounded),
    };
    const boundaryKey = Key('nav-artwork');
    const footer = CmsPageComponent(
      id: 'footer',
      type: 'navigation',
      enabled: true,
      settings: {
        'sale_use_custom_icon_color': true,
        'sale_icon_color': '#FFC21A',
        'sale_use_custom_icon_fill_color': true,
        'sale_icon_fill_color': '#FFC21A',
      },
    );
    for (final direction in TextDirection.values) {
      for (final active in tabs.keys) {
        await tester.pumpWidget(
          Directionality(
            textDirection: direction,
            child: Center(
              child: RepaintBoundary(
                key: boundaryKey,
                child: SizedBox(
                  width: 360,
                  height: 28,
                  child: Row(
                    children: [
                      for (final tab in tabs.entries)
                        Expanded(
                          child: Center(
                            child: FooterNavigationIcon(
                              footer: footer,
                              itemId: tab.key,
                              selected: active == tab.key,
                              icon: active == tab.key
                                  ? tab.value.$2
                                  : tab.value.$1,
                              color: active == tab.key ? teal : inactive,
                              size: 24,
                              boxSize: 28,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        // Layout is independent of font hinting. Check every hit box and
        // glyph scale before inspecting platform-specific raster output.
        final visualOrder = direction == TextDirection.rtl
            ? tabs.keys.toList().reversed.toList()
            : tabs.keys.toList();
        final origin = tester.getTopLeft(find.byKey(boundaryKey));
        for (final (index, id) in visualOrder.indexed) {
          final icon = find.byKey(Key('cms-bottom-nav-icon-box-$id'));
          expect(tester.getSize(icon), const Size.square(28));
          expect(
            tester.getCenter(icon) - origin,
            Offset(36.0 + 72 * index, 14),
          );
          if (id == 'sale') continue;
          final glyph = tester.widget<Icon>(
            find.descendant(of: icon, matching: find.byType(Icon)),
          );
          final expected = tabs[id]!;
          expect(glyph.icon, id == active ? expected.$2 : expected.$1);
          final scale = switch (id) {
            'home' => active == id ? 1.0 : .94,
            'categories' => .97,
            'wishlist' => .91,
            'account' => 1.10,
            _ => throw StateError('Unknown tab $id'),
          };
          expect(glyph.size, closeTo(24 * scale, .001));
        }
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(boundaryKey),
        );
        // Supersample the 24dp art so one thresholded edge moves by at
        // most 1/6 dp, well below the visible spacing tolerances below.
        const ratio = 6;
        const rowWidth = 360 * ratio;
        const tabWidth = 72 * ratio;
        final rgba = (await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: ratio.toDouble());
          final bytes = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          image.dispose();
          return bytes;
        }))!;
        final bounds = <Rect>[];
        for (var column = 0; column < 5; column++) {
          Rect? ink;
          for (var y = 0; y < 28 * ratio; y++) {
            for (var x = column * tabWidth; x < (column + 1) * tabWidth; x++) {
              final offset = (y * rowWidth + x) * 4;
              if (rgba.getUint8(offset + 3) < 128) continue;
              final point = Rect.fromLTWH(
                x / ratio,
                y / ratio,
                1 / ratio,
                1 / ratio,
              );
              ink = ink?.expandToInclude(point) ?? point;
              if (column == 2 && rgba.getUint8(offset + 3) == 255) {
                expect(rgba.getUint32(offset), 0xFFC21AFF);
              }
            }
          }
          bounds.add(ink!);
        }
        final state = '$direction with $active selected';
        final gaps = <double>[];
        for (final (index, box) in bounds.indexed) {
          final id = visualOrder[index];
          final reason = '$state, $id ink $box';
          expect(box.center.dx, closeTo(36 + 72 * index, .35), reason: reason);
          expect(box.center.dy, closeTo(14, .6), reason: reason);
          // The Material house and heart are wider than the grid/person.
          // CoreText and FreeType round their outer edges differently.
          // Compare each glyph with its own ink width, keeping the same limit.
          final inkWidth = switch (id) {
            'home' => 18.5,
            'wishlist' => 18.0,
            'sale' => 17.75,
            _ => 17.5,
          };
          expect(box.width, closeTo(inkWidth, .85), reason: reason);
          if (index == 2) {
            // The original flame rises above the other icons without widening.
            final height = active == 'sale' ? 21.9 : 21.45;
            expect(box.height, closeTo(height, .45), reason: reason);
          } else {
            expect(box.height, closeTo(17.5, .85), reason: reason);
          }
          if (index != 0) {
            final previous = bounds[index - 1];
            gaps.add(box.left - previous.right);
            expect(
              box.center.dx - previous.center.dx,
              closeTo(72, .35),
              reason: reason,
            );
            expect(gaps.last, closeTo(54, .8), reason: reason);
          }
        }
        gaps.sort();
        expect(gaps.last - gaps.first, lessThan(.85), reason: state);
        final hole = (56 * ratio ~/ 3) * rowWidth + rowWidth ~/ 2;
        expect(rgba.getUint8(hole * 4 + 3), lessThan(128));
      }
    }
  });

  test(
    'flame has yellow body, teal outline and transparent center at 14–40 px',
    () async {
      for (int size = 14; size <= 40; size++) {
        int previousOutlinePixels = 0;
        for (final selected in [false, true]) {
          final recorder = ui.PictureRecorder();
          final painter = FooterFlamePainter(teal, yellow, selected);
          painter.paint(Canvas(recorder), Size.square(size.toDouble()));
          final picture = recorder.endRecording();
          final image = await picture.toImage(size, size);
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          int outlinePixels = 0;
          int fillPixels = 0;
          for (int offset = 0; offset < data.lengthInBytes; offset += 4) {
            // Small strokes cover fractional pixels. Check the visible hue
            // without requiring the whole stroke to land on integer bounds.
            final red = data.getUint8(offset);
            final blue = data.getUint8(offset + 2);
            if (data.getUint8(offset + 3) > 128 && blue > red) outlinePixels++;
            if (data.getUint32(offset) == 0xFFC21AFF) fillPixels++;
          }
          final center = (size * (size * 17 / 24).floor() + size ~/ 2) * 4;
          expect(data.getUint8(center + 3), lessThan(128));
          expect(fillPixels, greaterThan(0));
          expect(outlinePixels, greaterThan(previousOutlinePixels));
          previousOutlinePixels = outlinePixels;
          image.dispose();
          picture.dispose();
        }
      }
    },
  );

  Future<void> show(
    WidgetTester tester,
    String id,
    IconData icon,
    Map<String, dynamic> settings,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.rtl,
        child: Center(
          child: FooterNavigationIcon(
            footer: CmsPageComponent(
              id: 'footer',
              type: 'navigation',
              enabled: true,
              settings: settings,
            ),
            itemId: id,
            selected: false,
            icon: icon,
            color: inactive,
            size: 24,
            boxSize: 28,
          ),
        ),
      ),
    );
  }

  testWidgets(
    'every navigation variant accepts separate outline and fill colors',
    (tester) async {
      const variants = {
        'home': [
          Icons.home_outlined,
          Icons.home_rounded,
          Icons.other_houses_outlined,
        ],
        'categories': [
          Icons.grid_view_outlined,
          Icons.view_list_outlined,
          Icons.category_outlined,
        ],
        'wishlist': [Icons.favorite_border_rounded, Icons.bookmark_border],
        'account': [
          Icons.person_outline_rounded,
          Icons.manage_accounts_outlined,
          Icons.account_circle_outlined,
        ],
        'sale': [
          Icons.percent_rounded,
          Icons.sell_outlined,
          Icons.confirmation_number_outlined,
        ],
        'search': [
          Icons.search,
          Icons.search_rounded,
          Icons.manage_search_outlined,
        ],
        'cart': [
          Icons.shopping_bag_outlined,
          Icons.shopping_cart_outlined,
          Icons.shopping_basket_outlined,
        ],
        'orders': [
          Icons.inventory_2_outlined,
          Icons.format_list_bulleted_rounded,
          Icons.receipt_long_outlined,
        ],
      };
      for (final entry in variants.entries) {
        final id = entry.key;
        for (final icon in entry.value) {
          await show(tester, id, icon, {
            '${id}_use_custom_icon_color': true,
            '${id}_icon_color': '256B73',
            '${id}_use_custom_icon_fill_color': true,
            '${id}_icon_fill_color': '#FFC21A',
          });
          final face = tester.widget<Icon>(find.byType(Icon));
          expect(face.color, yellow);
          final stroke = tester
              .widgetList<RichText>(find.byType(RichText))
              .singleWhere(
                (text) =>
                    text.text.style?.foreground?.style == PaintingStyle.stroke,
              );
          expect(
            stroke.text.style!.foreground!.color.toARGB32(),
            teal.toARGB32(),
          );
          expect(
            stroke.text.toPlainText(),
            String.fromCharCode(face.icon!.codePoint),
          );
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets(
    'disabled and malformed saved overrides leave the original glyph and theme intact',
    (tester) async {
      for (final invalid in [false, true]) {
        await show(tester, 'sale', Icons.local_fire_department_outlined, {
          'sale_use_custom_icon_color': invalid,
          'sale_icon_color': invalid ? '#notRGB' : '#256B73',
          'sale_use_custom_icon_fill_color': invalid,
          'sale_icon_fill_color': invalid ? '' : '#FFC21A',
        });
        final icon = tester.widget<Icon>(find.byType(Icon));
        expect(icon.icon, Icons.local_fire_department_outlined);
        expect(icon.color, inactive);
      }
    },
  );
}
