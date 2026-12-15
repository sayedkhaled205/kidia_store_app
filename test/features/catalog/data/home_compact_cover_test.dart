import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_design_hydration58.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_product_model.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_image_swiper.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card_data.dart';

const full = 'https://example.test/full.jpg';
const large = 'https://example.test/large.jpg';
const compact = 'https://example.test/compact.jpg';
CatalogProductModel product(String srcset) => CatalogProductModel.fromJson({
  'id': 1,
  'images': [
    {'src': full, 'srcset': srcset},
    {'src': 'https://example.test/second.jpg'},
  ],
});

void main() {
  test('compact cards keep the standard gallery and detail URLs', () {
    final item = product('$large 1536w, $compact 768w, $full 2048w');
    final standard = StoreProductCardData.catalog(item);
    final small = StoreProductCardData.catalog(item, preferCompactCover: true);
    expect(small.compactCoverUrl, compact);
    expect(small.images, standard.images);
    expect(item.images.first.source.toString(), full);
    expect(small.currentPrice, standard.currentPrice);
    expect(small.isInStock, standard.isInStock);
    final invalid = product('http://example.test/x.jpg 768w, junk 900w');
    expect(
      StoreProductCardData.catalog(invalid, preferCompactCover: true)
          .compactCoverUrl,
      isNull,
    );
  });

  test(
    'Home cover uses an advertised HTTPS size, without changing detail or swipe order',
    () {
      final item = product(
        '$large 1536w, https://example.test/m.jpg 1024w, $compact 768w, $full 2048w, https://example.test/s.jpg 300w',
      );
      final home = StoreProductCardData.home(homeProductFromCatalog(item));
      expect(home.compactCoverUrl, compact);
      expect(home.images, [large, 'https://example.test/second.jpg']);
      expect(item.images.first.source.toString(), full);
      expect(StoreProductCardData.catalog(item).compactCoverUrl, isNull);
    },
  );

  test('Tiny, malformed and insecure variants cannot replace the cover', () {
    final item = product(
      'http://example.test/x.jpg 768w, $compact 767w, junk 820w, javascript:alert(1) 1024w',
    );
    expect(homeProductFromCatalog(item).compactCoverUrl, isNull);
    expect(item.images.first.cardSource.toString(), full);
  });

  testWidgets(
    'Home selects by actual pixels, falls back to the original card and keeps galleries intact',
    (tester) async {
      Future<AppNetworkImage> display(
        double width,
        double height,
        double dpr, {
        bool swipe = false,
      }) async {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(devicePixelRatio: dpr),
              child: Center(
                child: SizedBox(
                  width: width,
                  height: height,
                  child: ProductImageSwiper(
                    imageUrls: const [large, full],
                    semanticLabel: 'cover',
                    enabled: swipe,
                    compactCoverUrl: compact,
                  ),
                ),
              ),
            ),
          ),
        );
        return tester.widget<AppNetworkImage>(
          find.byType(AppNetworkImage).first,
        );
      }

      final small = await display(164, 182, 3);
      expect(small.imageUrl, compact);
      expect((small.errorWidget as AppNetworkImage).imageUrl, large);
      expect((await display(192, 192, 4)).imageUrl, compact);
      expect((await display(192, 200, 4)).imageUrl, large);
      expect((await display(400, 300, 3)).imageUrl, large);
      expect((await display(192, 200, 4, swipe: true)).imageUrl, large);
      final first = await display(164, 182, 3, swipe: true);
      expect(first.imageUrl, compact);
      expect(first.semanticLabel, 'cover 1');
      expect((first.errorWidget as AppNetworkImage).imageUrl, large);
      expect(find.byType(PageView), findsOneWidget);
      expect(find.byType(AnimatedContainer), findsNWidgets(2));

      Future<void> swipePage(double dx) async {
        await tester.drag(find.byType(PageView), Offset(dx, 0));
        // Finish the page snap without waiting for the image loading animation.
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }

      await swipePage(-154);
      final second = tester.widget<AppNetworkImage>(
        find.byType(AppNetworkImage),
      );
      expect(second.imageUrl, full);
      expect(second.semanticLabel, 'cover 2');
      await swipePage(154);
      expect(
        tester.widget<AppNetworkImage>(find.byType(AppNetworkImage)).imageUrl,
        compact,
      );
    },
  );
}
