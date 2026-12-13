import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_attribute.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_variation.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_card.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/product/presentation/product_detail_screen.dart';
import 'package:mobishop_store_app/features/product/presentation/product_size_chart.dart';

import '../support/product_test_data.dart';

CmsPageLayout productLayout(String section, Map<String, dynamic> settings) {
  final fallback = CmsPageLayout.fallback('product');
  return CmsPageLayout(
    page: fallback.page,
    header: fallback.header,
    footer: fallback.footer,
    settings: fallback.settings,
    elements: [
      for (final element in fallback.elements)
        CmsPageComponent(
          id: element.id,
          type: element.type,
          enabled: element.id == section,
          settings: element.id == section ? settings : element.settings,
        ),
    ],
  );
}

Future<void> pumpProduct(
  WidgetTester tester,
  ProductFakeCatalogRepository repository,
  CmsPageLayout layout,
) async {
  await tester.binding.setSurfaceSize(const Size(600, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        cmsPageLayoutProvider.overrideWith(
          (ref, page) async =>
              page == 'product' ? layout : CmsPageLayout.fallback(page),
        ),
      ],
      child: MaterialApp(
        home: ProductDetailScreen(
          productId: repository.product.id,
          repository: repository,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('related products fill the section in four rows of two', (
    tester,
  ) async {
    final repository = ProductFakeCatalogRepository()
      ..relatedProducts = [
        for (var id = 61; id <= 70; id++)
          CatalogProduct(
            id: id,
            name: 'Related $id',
            slug: 'related-$id',
            type: 'simple',
            prices: testMoney,
          ),
      ];
    await pumpProduct(
      tester,
      repository,
      productLayout('related_products', {
        'columns': 2,
        'gap': 8,
        'outer_horizontal_padding': 0,
        'top_spacing': 20,
      }),
    );
    final title = find.byKey(const Key('related-products-button'));
    final label = find.descendant(of: title, matching: find.byType(Text));
    expect(tester.widget<Text>(label).style!.fontSize, closeTo(26 * .8, .01));
    expect(repository.relatedQueries.single.perPage, 8);
    final cards = find.byType(CatalogProductCard);
    expect(cards, findsNWidgets(8));
    for (final width in [320.0, 390.0, 430.0]) {
      await tester.binding.setSurfaceSize(Size(width, 1400));
      await tester.pumpAndSettle();
      final section = tester.getRect(title);
      for (var i = 0; i < 8; i += 2) {
        final first = tester.getRect(cards.at(i));
        final second = tester.getRect(cards.at(i + 1));
        expect(first.left, closeTo(section.left, .01));
        expect(second.right, closeTo(section.right, .01));
        expect(second.left - first.right, closeTo(8, .01));
        expect(first.top, closeTo(second.top, .01));
        if (i != 0) {
          expect(
            first.top,
            greaterThan(tester.getRect(cards.at(i - 2)).bottom),
          );
        }
      }
      expect(tester.takeException(), isNull);
    }
  });

  for (final geometry in [
    (columns: 2, gap: 0.0, sides: 0.0, top: 0.0),
    (columns: 2, gap: 2.0, sides: 16.0, top: 20.0),
    (columns: 4, gap: 32.0, sides: 28.0, top: 48.0),
  ]) {
    testWidgets('related grid honors saved geometry $geometry', (tester) async {
      final repository = ProductFakeCatalogRepository()
        ..relatedProducts = [
          for (var id = 61; id <= 64; id++)
            CatalogProduct(
              id: id,
              name: 'Related $id',
              slug: 'related-$id',
              type: 'simple',
              prices: testMoney,
            ),
        ];
      await pumpProduct(
        tester,
        repository,
        productLayout('related_products', {
          'columns': geometry.columns,
          'gap': geometry.gap,
          'outer_horizontal_padding': geometry.sides,
          'top_spacing': geometry.top,
          'show_name': false,
          'show_price': false,
          'show_regular_price': false,
          'show_rating': false,
          'quick_add_enabled': false,
          'show_quick_add': false,
        }),
      );
      final cards = find.byType(CatalogProductCard);
      expect(cards, findsNWidgets(4));
      final header = tester.getRect(
        find.byKey(const Key('related-products-button')),
      );
      final first = tester.getRect(cards.at(0));
      final second = tester.getRect(cards.at(1));
      final expectedWidth =
          (header.width -
              geometry.sides * 2 -
              geometry.gap * (geometry.columns - 1)) /
          geometry.columns;
      expect(first.left - header.left, closeTo(geometry.sides, .01));
      expect(first.top - header.bottom, closeTo(geometry.top, .01));
      expect(first.width, closeTo(expectedWidth, .01));
      expect(second.top, closeTo(first.top, .01));
      expect(second.left - first.right, closeTo(geometry.gap, .01));
      if (geometry.columns == 4) {
        final last = tester.getRect(cards.at(3));
        expect(last.top, closeTo(first.top, .01));
        expect(header.right - last.right, closeTo(geometry.sides, .01));
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final scenario in [
    (name: 'Size', taxonomy: 'pa_size', show: true, expected: true),
    (name: 'المقاس', taxonomy: 'pa_المقاس', show: true, expected: true),
    (name: 'Taille', taxonomy: 'pa_taille', show: true, expected: true),
    (name: 'المقاس', taxonomy: 'pa_المقاس', show: false, expected: false),
    (name: 'اللون', taxonomy: 'pa_color', show: true, expected: false),
  ]) {
    testWidgets(
      'size chart respects localized attribute and switch $scenario',
      (tester) async {
        final variation = CatalogVariation(
          id: 101,
          attributes: [
            CatalogVariationAttribute(name: scenario.name, value: 'Small'),
          ],
          prices: testMoney,
        );
        final product = CatalogProduct(
          id: 42,
          name: 'Sized product',
          slug: 'sized-product',
          type: 'variable',
          prices: testMoney,
          isInStock: true,
          attributes: [
            CatalogProductAttribute(
              id: 1,
              name: scenario.name,
              taxonomy: scenario.taxonomy,
              hasVariations: true,
              terms: const [
                CatalogAttributeTerm(id: 11, name: 'Small', slug: 's'),
              ],
            ),
          ],
          variations: [variation],
        );
        await pumpProduct(
          tester,
          ProductFakeCatalogRepository(
            product: product,
            variations: [variation],
          ),
          productLayout('variations', {
            'show_size_chart': scenario.show,
            'size_chart_label': 'دليل مقاسات المتجر',
          }),
        );
        final button = find.byKey(const Key('product-size-chart'));
        expect(button, scenario.expected ? findsOneWidget : findsNothing);
        if (scenario.expected) {
          expect(find.text('دليل مقاسات المتجر'), findsOneWidget);
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(find.byType(ProductSizeChart), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
