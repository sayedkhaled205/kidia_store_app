import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_frame.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';

void main() {
  for (final position in ['below', 'image_bottom', 'off']) {
    testWidgets(
      'adjacent promotions respect the configured gap with indicators $position',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);
        final slider = HeroSliderBlock(
          id: 'slider',
          enabled: true,
          presentation: const HomeBlockPresentation(spaceDown: 5),
          items: [
            for (final id in ['slide-1', 'slide-2'])
              HeroSlide(
                id: id,
                imageUrl: '',
                title: null,
                subtitle: null,
                buttonLabel: null,
                buttonPosition: 'end',
                action: null,
              ),
          ],
          aspectRatio: 2,
          autoPlay: false,
          intervalMilliseconds: 3000,
          borderRadius: 8,
          horizontalPadding: 21,
          imageFit: 'contain',
          overlayPosition: 'start',
          overlayStrength: 0,
          textColor: '#FFFFFF',
          showIndicators: position != 'off',
          indicatorStyle: 'pill',
          indicatorPosition: position == 'off' ? 'below' : position,
        );
        const action = HomeAction(type: 'category', value: '44');
        const banner = ImageBannerBlock(
          id: 'banner',
          enabled: true,
          presentation: HomeBlockPresentation(spaceUp: 3),
          imageUrl: '',
          aspectRatio: 3,
          borderRadius: 8,
          semanticLabel: 'Sale',
          title: null,
          subtitle: null,
          buttonLabel: null,
          imageFit: 'cover',
          overlayStrength: 0,
          textColor: '#FFFFFF',
          action: action,
        );
        HomeAction? tapped;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  HomeBlockFrame(
                    block: slider,
                    child: HeroSliderBlockWidget(
                      block: slider,
                      onAction: (_) {},
                    ),
                  ),
                  HomeBlockFrame(
                    block: banner,
                    child: ImageBannerBlockWidget(
                      block: banner,
                      onAction: (a) => tapped = a,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        final photo = tester.getRect(find.byType(PageView));
        final bannerImage = find.descendant(
          of: find.byType(ImageBannerBlockWidget),
          matching: find.byType(AspectRatio),
        );
        final strip = tester.getRect(bannerImage);
        expect(photo.left, 21);
        expect(photo.top, 4);
        expect(photo.width, 348);
        expect(strip.left, 16);
        expect(strip.width, 358);
        final dots = find.descendant(
          of: find.byType(HeroSliderBlockWidget),
          matching: find.byType(AnimatedContainer),
        );
        if (position == 'below') {
          final first = tester.getRect(dots.first);
          expect(first.top - photo.bottom, 6);
          expect(strip.top - first.bottom, 8 + 5 + 3);
        } else {
          expect(strip.top - photo.bottom, 8 + 5 + 3);
          if (position == 'off') {
            expect(dots, findsNothing);
          } else {
            expect(tester.getRect(dots.first).bottom, lessThan(photo.bottom));
          }
        }
        expect(
          tester.getRect(find.byType(ImageBannerBlockWidget)).bottom -
              strip.bottom,
          closeTo(4, .001),
        );
        await tester.tap(bannerImage);
        expect(tapped, same(action));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
