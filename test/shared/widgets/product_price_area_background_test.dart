import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card_data.dart';

const _product = StoreProductCardData(
  id: 12,
  name: 'Kids outfit',
  images: [],
  currentPrice: '375 EGP',
  regularPrice: '470 EGP',
  isDiscounted: true,
  isInStock: true,
  isOnSale: true,
  averageRating: 0,
  reviewCount: 0,
);

void main() {
  for (final direction in TextDirection.values) {
    for (final fit in [true, false]) {
      testWidgets(
        'price background preserves image, size and taps $direction fit=$fit',
        (tester) async {
          final boundaryKey = GlobalKey();
          var taps = 0;
          Future<void> pump(String? color) async {
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: Directionality(
                    textDirection: direction,
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: RepaintBoundary(
                        key: boundaryKey,
                        child: SizedBox(
                          width: 180,
                          height: fit ? null : 250,
                          child: StoreProductCard(
                            product: _product,
                            fitImageRatio: fit,
                            onTap: () => taps++,
                            settings: CmsPageComponent(
                              id: 'product_grid',
                              type: 'product_grid',
                              enabled: true,
                              settings: {
                                'card_background_color': '#123456',
                                'card_radius': 0,
                                'card_style': 'minimal',
                                'show_name': false,
                                'show_rating': false,
                                'quick_add_enabled': false,
                                'show_wishlist': false,
                                'price_area_background_color': ?color,
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
          }

          Future<({int width, int height, List<int> pixels})> pixels() async {
            return (await tester.runAsync(() async {
              final boundary =
                  boundaryKey.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary;
              final image = await boundary.toImage(pixelRatio: 1);
              final data = await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              );
              final result = (
                width: image.width,
                height: image.height,
                pixels: data!.buffer.asUint8List().toList(),
              );
              image.dispose();
              return result;
            }))!;
          }

          await pump(null);
          final before = await pixels();
          final imageBefore = tester.getRect(
            find
                .descendant(
                  of: find.byType(StoreProductCard),
                  matching: find.byType(AspectRatio),
                )
                .first,
          );
          final footerPixel = ((before.height - 3) * before.width + 4) * 4;
          expect(before.pixels.sublist(footerPixel, footerPixel + 4), [
            0x12,
            0x34,
            0x56,
            255,
          ]);

          await pump('#DDEEFF');
          final after = await pixels();
          final imageAfter = tester.getRect(
            find
                .descendant(
                  of: find.byType(StoreProductCard),
                  matching: find.byType(AspectRatio),
                )
                .first,
          );
          expect((after.width, after.height), (before.width, before.height));
          expect(imageAfter, imageBefore);
          final imageBytes = imageBefore.height.floor() * before.width * 4;
          expect(after.pixels.take(imageBytes), before.pixels.take(imageBytes));
          expect(after.pixels.sublist(footerPixel, footerPixel + 4), [
            0xDD,
            0xEE,
            0xFF,
            255,
          ]);
          expect(find.text('375 EGP'), findsOneWidget);
          expect(find.text('470 EGP'), findsOneWidget);
          await tester.tap(find.text('375 EGP'));
          expect(taps, 1);
          await tester.tapAt(imageAfter.center);
          expect(taps, 2);

          // WordPress and the central schema also accept shorthand hex colors.
          await pump('#aBc');
          final shorthand = await pixels();
          expect(
            shorthand.pixels.take(imageBytes),
            before.pixels.take(imageBytes),
          );
          expect(shorthand.pixels.sublist(footerPixel, footerPixel + 4), [
            0xAA,
            0xBB,
            0xCC,
            255,
          ]);

          // Invalid/absent older settings inherit the surface instead of coloring the image.
          await pump('not-a-color');
          final fallback = await pixels();
          expect(fallback.pixels.sublist(footerPixel, footerPixel + 4), [
            0x12,
            0x34,
            0x56,
            255,
          ]);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
