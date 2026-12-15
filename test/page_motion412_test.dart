import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/shared/widgets/common/image_page_scroll_physics.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_image_swiper.dart';

void main() {
  for (final rtl in [false, true]) {
    testWidgets('Image paging keeps native drag targeting RTL $rtl', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: const Center(
            child: SizedBox(
              width: 240,
              height: 270,
              child: ProductImageSwiper(
                imageUrls: ['https://store.example/a.webp', 'https://store.example/b.webp'],
                semanticLabel: 'Gallery',
                enabled: true,
              ),
            ),
          ),
        ),
      ));
      final pages = find.byType(PageView);
      final position = tester.state<ScrollableState>(find.byType(Scrollable)).position;
      expect(position.physics.spring.stiffness, const ImagePageScrollPhysics().spring.stiffness);
      expect(tester.widget<PageView>(pages).pageSnapping, isTrue);
      final sign = rtl ? 1.0 : -1.0;
      Future<void> swipe(double px) async {
        final gesture = await tester.startGesture(tester.getCenter(pages));
        await gesture.moveBy(Offset(36 * sign, 0));
        await tester.pump(const Duration(milliseconds: 40));
        await gesture.moveBy(Offset(px * sign, 0));
        await tester.pump(const Duration(milliseconds: 90));
        await gesture.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
      }
      await swipe(68);
      expect(position.pixels, closeTo(0, 1));
      await swipe(158);
      expect(position.pixels, closeTo(240, 1));
      await tester.pumpWidget(const SizedBox());
    });
  }
}