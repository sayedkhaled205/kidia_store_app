import 'package:mobishop_store_app/features/catalog/data/models/catalog_product_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_attribute.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_variation.dart';
import 'package:mobishop_store_app/features/product/application/product_detail_controller.dart';
import 'package:mobishop_store_app/features/product/presentation/widgets/product_option_tiles.dart';
import 'package:mobishop_store_app/features/product/presentation/widgets/unavailable_product_option.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';

import '../support/product_test_data.dart';

void main() {
  testWidgets('sold-out color uses its own public photo without a variant', (
    tester,
  ) async {
    final product = CatalogProductModel.fromJson({
      'id': 42,
      'name': 'Chair',
      'type': 'variable',
      'is_in_stock': true,
      'is_purchasable': true,
      'images': [
        {
          'id': 72,
          'src': 'https://example.org/green.jpg',
          'thumbnail': 'https://example.org/green-small.jpg',
        },
        {'id': 71, 'src': 'https://example.org/blue.jpg'},
      ],
      'attributes': [
        {
          'name': 'اللون',
          'taxonomy': 'pa_color',
          'has_variations': true,
          'terms': [
            {'name': 'Blue', 'slug': 'blue', 'mobishop_image_id': 71},
            {
              'name': 'Dark green',
              'slug': 'dark-green',
              'mobishop_image_id': 72,
            },
            {'name': 'Red', 'slug': 'red', 'mobishop_image_id': 95},
          ],
        },
      ],
      'variations': [
        {
          'id': 123,
          'attributes': [
            {'name': 'اللون', 'taxonomy': 'pa_color', 'value': 'blue'},
          ],
        },
      ],
    }).toEntity();
    final controller = ProductDetailController(
      productId: product.id,
      repository: ProductFakeCatalogRepository(product: product),
    );
    addTearDown(controller.dispose);
    await controller.load();
    await tester.pump();
    final group = controller.optionGroups.single;
    expect(controller.isOptionAvailable(group.key, 'dark-green'), isFalse);
    expect(controller.imageForOption(group.key, 'red'), isNull);
    expect(controller.isOptionAvailable(group.key, 'blue'), isTrue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProductOptionTiles(controller: controller, group: group),
        ),
      ),
    );
    final unavailable = find.byKey(
      const Key('product-option-pa_color-dark-green'),
    );
    final label = find.byKey(
      const Key('product-color-name-pa_color-dark-green'),
    );
    expect(tester.widget<Text>(label).data, 'Dark green');
    expect(
      tester.getRect(label).top,
      greaterThan(tester.getRect(unavailable).bottom),
    );
    final disabled = find.descendant(
      of: unavailable,
      matching: find.byType(UnavailableProductOption),
    );
    expect(
      tester.widget<UnavailableProductOption>(disabled).desaturate,
      isTrue,
    );
    final photo = find.descendant(
      of: disabled,
      matching: find.byType(AppNetworkImage),
    );
    expect(
      tester.widget<AppNetworkImage>(photo).imageUrl,
      'https://example.org/green-small.jpg',
    );
    await tester.tap(unavailable);
    await tester.tap(label);
    expect(controller.selectedAttributes, isEmpty);
    expect(controller.canAddToCart, isFalse);
    await tester.tap(find.byKey(const Key('product-option-pa_color-blue')));
    expect(controller.selectedVariation?.id, 123);
    expect(tester.takeException(), isNull);
  });

  for (final direction in TextDirection.values) {
    testWidgets(
      'photo captions stay on one line and clear on press $direction',
      (tester) async {
        final controller = ProductDetailController(
          productId: 42,
          repository: ProductFakeCatalogRepository(
            product: variableProduct,
            variations: [
              for (final item in testVariations)
                CatalogVariation(
                  id: item.id,
                  isInStock: item.isInStock,
                  attributes: item.attributes,
                  image: CatalogImage(
                    source: Uri.parse('https://example.com/${item.id}.jpg'),
                  ),
                ),
            ],
          ),
        );
        addTearDown(controller.dispose);
        await controller.load();
        await tester.pump();
        const group = ProductOptionGroup(
          key: 'pa_color',
          label: 'Color',
          values: [
            ProductOptionValue(value: 'red', label: 'dark orange'),
            ProductOptionValue(value: 'blue', label: 'أزرق داكن'),
          ],
        );
        for (final scale in [1.0, 1.8]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Directionality(
                  textDirection: direction,
                  child: MediaQuery(
                    data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                    child: SizedBox(
                      width: 288,
                      child: AnimatedBuilder(
                        animation: controller,
                        builder: (_, _) => ProductOptionTiles(
                          controller: controller,
                          group: group,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          final red = find.byKey(const Key('product-option-pa_color-red'));
          final blue = find.byKey(const Key('product-option-pa_color-blue'));
          for (final option in group.values) {
            final caption = find.text(option.label);
            final text = tester.widget<Text>(caption);
            expect(text.maxLines, 1);
            expect(text.softWrap, isFalse);
            expect(
              find.ancestor(of: caption, matching: find.byType(FittedBox)),
              findsOneWidget,
            );
            final ink = tester.widget<InkWell>(
              find.ancestor(of: caption, matching: find.byType(InkWell)),
            );
            expect(ink.highlightColor, Colors.transparent);
            expect(ink.splashFactory, NoSplash.splashFactory);
          }
          expect(
            (tester.getCenter(red).dx - tester.getCenter(blue).dx).abs(),
            greaterThan(tester.getSize(red).width + 8),
          );
          final style = tester.widget<Text>(find.text('dark orange')).style;
          await tester.tap(find.text('dark orange'));
          await tester.pump();
          expect(controller.selectedAttributes['pa_color'], 'red');
          expect(tester.widget<Text>(find.text('dark orange')).style, style);
          final material = tester.widget<Material>(
            find.descendant(of: red, matching: find.byType(Material)).first,
          );
          expect((material.shape! as RoundedRectangleBorder).side.width, 1.5);
          expect(tester.takeException(), isNull);
        }
      },
    );

    for (final width in [320.0, 360.0, 390.0, 844.0, 768.0, 1024.0]) {
      for (final scale in [1.0, 1.8]) {
        testWidgets('compact sizes $width $scale $direction', (tester) async {
          tester.view.physicalSize = Size(width, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final sizes = ['0-3m', '3-6m', '6-9m', '9-12m', '12-18m', '18-24m'];
          final product = CatalogProduct(
            id: 88,
            name: 'Baby set',
            prices: testMoney,
            isInStock: true,
            isPurchasable: true,
            slug: 'baby',
            type: 'variable',
            attributes: [
              CatalogProductAttribute(
                id: 1,
                name: 'Size',
                taxonomy: 'pa_size',
                hasVariations: true,
                terms: [
                  for (var i = 0; i < sizes.length; i++)
                    CatalogAttributeTerm(
                      id: i + 1,
                      name: sizes[i],
                      slug: sizes[i],
                    ),
                ],
              ),
            ],
          );
          final controller = ProductDetailController(
            productId: 88,
            repository: ProductFakeCatalogRepository(
              product: product,
              variations: [
                for (var i = 0; i < sizes.length; i++)
                  CatalogVariation(
                    id: i + 100,
                    isInStock: i != 5,
                    attributes: [
                      CatalogVariationAttribute(name: 'Size', value: sizes[i]),
                    ],
                  ),
              ],
            ),
          );
          addTearDown(controller.dispose);
          await controller.load();
          await tester.pump();
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: MediaQuery(
                  data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                  child: Directionality(
                    textDirection: direction,
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: AnimatedBuilder(
                        animation: controller,
                        builder: (_, _) => ProductOptionTiles(
                          controller: controller,
                          group: controller.optionGroups.single,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          final first = find.byKey(
            Key('product-option-pa_size-${sizes.first}'),
          );
          final last = find.byKey(Key('product-option-pa_size-${sizes.last}'));
          expect(
            find.descendant(
              of: last,
              matching: find.byType(UnavailableProductOption),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: first,
              matching: find.byType(UnavailableProductOption),
            ),
            findsNothing,
          );
          final expected = Size.square(52 * scale);
          expect(tester.getSize(first), expected);
          expect(tester.getSize(last), expected);
          final rowWidth =
              expected.width * sizes.length + 8 * (sizes.length - 1);
          if (width - 36 >= rowWidth) {
            expect(tester.getTopLeft(first).dy, tester.getTopLeft(last).dy);
          } else {
            expect(
              tester.getTopLeft(last).dy,
              greaterThan(tester.getTopLeft(first).dy),
            );
          }
          for (final name in sizes) {
            final text = tester.widget<Text>(find.text(name).first);
            expect(text.maxLines, 1);
            expect(text.softWrap, false);
            expect(
              find.ancestor(
                of: find.text(name).first,
                matching: find.byType(FittedBox),
              ),
              findsOneWidget,
            );
          }
          await tester.tap(last);
          expect(controller.selectedAttributes, isEmpty);
          await tester.tap(first);
          await tester.pump();
          expect(controller.selectedVariation?.id, 100);
          ProductPurchaseSelection? purchase;
          await controller.addToCart((value) async {
            purchase = value;
          });
          expect(purchase?.variationId, 100);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets(
    'a sold-out color keeps its photo but has a grayscale diagonal treatment',
    (tester) async {
      final blue = testVariations.last;
      final controller = ProductDetailController(
        productId: 42,
        repository: ProductFakeCatalogRepository(
          product: variableProduct,
          variations: [
            ...testVariations.take(2),
            CatalogVariation(
              id: blue.id,
              attributes: blue.attributes,
              isInStock: false,
              image: CatalogImage(
                source: Uri.parse('https://example.com/blue.jpg'),
              ),
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);
      await controller.load();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProductOptionTiles(
              controller: controller,
              group: controller.optionGroups.firstWhere(
                (group) => group.key == 'pa_color',
              ),
            ),
          ),
        ),
      );

      final soldOut = find.byKey(const Key('product-option-pa_color-blue'));
      expect(
        find.descendant(
          of: soldOut,
          matching: find.byType(UnavailableProductOption),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: soldOut, matching: find.byType(ColorFiltered)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: soldOut, matching: find.byType(AppNetworkImage)),
        findsOneWidget,
      );
      final caption = find.byKey(const Key('product-color-name-pa_color-blue'));
      expect(tester.widget<Text>(caption).data, 'Blue');
      expect(
        tester.getRect(caption).top,
        greaterThan(tester.getRect(soldOut).bottom),
      );
      await tester.tap(soldOut);
      await tester.tap(caption);
      expect(controller.selectedAttributes, isEmpty);
    },
  );

  testWidgets(
    'color photos match the selected combination; missing photos keep labels',
    (tester) async {
      final redSmall = CatalogImage(
        source: Uri.parse('https://example.com/red-small.jpg'),
      );
      final redMedium = CatalogImage(
        source: Uri.parse('https://example.com/red-medium.jpg'),
        thumbnail: Uri.parse('https://example.com/red-medium-small.jpg'),
      );
      final variants = [
        for (var i = 0; i < testVariations.length; i++)
          CatalogVariation(
            id: testVariations[i].id,
            attributes: testVariations[i].attributes,
            isInStock: testVariations[i].isInStock,
            image: i == 0
                ? redSmall
                : i == 1
                ? redMedium
                : null,
          ),
      ];
      final controller = ProductDetailController(
        productId: 42,
        repository: ProductFakeCatalogRepository(
          product: variableProduct,
          variations: variants,
        ),
      );
      addTearDown(controller.dispose);
      await controller.load();
      await tester.pump();
      expect(controller.imageForOption('pa_color', 'red'), same(redSmall));
      expect(controller.imageForOption('pa_color', 'blue'), isNull);
      controller.selectOption('pa_size', 'm');
      expect(controller.imageForOption('pa_color', 'red'), same(redMedium));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProductOptionTiles(
              controller: controller,
              group: controller.optionGroups.firstWhere(
                (g) => g.key == 'pa_color',
              ),
            ),
          ),
        ),
      );
      expect(
        tester.widget<AppNetworkImage>(find.byType(AppNetworkImage)).imageUrl,
        redMedium.thumbnail.toString(),
      );
      final red = find.byKey(const Key('product-option-pa_color-red'));
      expect(tester.getSize(red), const Size.square(52));
      expect(find.byTooltip('Red'), findsOneWidget);
      expect(find.text('Blue'), findsOneWidget);
      final caption = find.byKey(const Key('product-color-name-pa_color-red'));
      expect(tester.widget<Text>(caption).data, 'Red');
      expect(
        tester.getCenter(caption).dx,
        closeTo(tester.getCenter(red).dx, .01),
      );
      expect(
        tester.getRect(caption).top,
        greaterThan(tester.getRect(red).bottom),
      );
      await tester.tap(caption);
      expect(controller.selectedAttributes['pa_color'], 'red');
      expect(controller.selectedAttributes['pa_size'], isNull);
      expect(controller.canAddToCart, isFalse);
      await tester.tap(find.byKey(const Key('product-option-pa_color-blue')));
      expect(controller.selectedAttributes['pa_color'], 'blue');
      expect(controller.selectedAttributes['pa_size'], isNull);
      expect(controller.canAddToCart, isFalse);
      controller.selectOption('pa_size', 'm');
      expect(controller.selectedVariation?.id, 103);
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
}
