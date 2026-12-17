import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_attribute.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_variation.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_change_source.dart';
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
  CmsPageLayout layout, {
  Locale locale = const Locale('en'),
  Size surface = const Size(600, 1400),
}) async {
  await tester.binding.setSurfaceSize(surface);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        cartBadgeCountProvider.overrideWithValue(0),
        cmsPageLayoutProvider.overrideWith(
          (ref, page) async =>
              page == 'product' ? layout : CmsPageLayout.fallback(page),
        ),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: ProductDetailScreen(
          productId: repository.product.id,
          repository: repository,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _LiveChartCatalog extends ProductFakeCatalogRepository
    implements CatalogChangeSource {
  final changes = StreamController<int>.broadcast();
  @override
  Stream<int> get catalogChanges => changes.stream;
}

void main() {
  testWidgets(
    'open chart follows saved measurements, added dimensions and removal',
    (tester) async {
      final store = _LiveChartCatalog();
      addTearDown(store.changes.close);
      CatalogProduct item(CatalogSizeChart? chart) => CatalogProduct(
        id: 145,
        name: 'Dress',
        slug: 'dress',
        type: 'simple',
        prices: testMoney,
        sizeChart: chart,
      );
      store.product = item(null);
      await pumpProduct(
        tester,
        store,
        productLayout('variations', {'show_size_chart': true}),
      );
      final link = find.byKey(const Key('product-size-chart'));
      expect(link, findsNothing);
      store.product = item(
        const CatalogSizeChart(
          columns: ['الطول'],
          rows: [
            (size: '4Y', values: ['39']),
          ],
        ),
      );
      store.changes.add(1);
      await tester.pumpAndSettle();
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.text('39'), findsOneWidget);
      store.product = item(
        const CatalogSizeChart(
          columns: ['الطول', 'طول الكم'],
          rows: [
            (size: '4Y', values: ['40', '38.5']),
          ],
        ),
      );
      store.changes.add(2);
      await tester.pumpAndSettle();
      expect(find.text('39'), findsNothing);
      expect(find.text('40'), findsOneWidget);
      expect(find.text('38.5'), findsOneWidget);
      store.product = item(null);
      store.changes.add(3);
      await tester.pumpAndSettle();
      expect(find.byType(ProductSizeChart), findsNothing);
      expect(link, findsNothing);
      expect(find.byType(ProductDetailScreen), findsOneWidget);
    },
  );

  testWidgets(
    'a merchant without measurement data retains the variation picker',
    (tester) async {
      await pumpProduct(
        tester,
        ProductFakeCatalogRepository(
          product: variableProduct,
          variations: testVariations,
        ),
        productLayout('variations', {'show_size_chart': true}),
      );
      expect(find.text('Size'), findsOneWidget);
      final link = find.byKey(const Key('product-size-chart'));
      expect(link, findsOneWidget);
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('size-chart-title')), findsOneWidget);
      expect(find.byType(ProductSizeChart), findsNothing);
    },
  );

  testWidgets(
    'manual sizes work without variations and cannot alter purchase',
    (tester) async {
      await pumpProduct(
        tester,
        ProductFakeCatalogRepository(
          product: const CatalogProduct(
            id: 145,
            name: 'Dress',
            slug: 'dress',
            type: 'simple',
            prices: testMoney,
            sizeChart: CatalogSizeChart(
              columns: ['الطول'],
              rows: [
                (size: 'One size', values: ['62.5']),
              ],
            ),
          ),
        ),
        productLayout('variations', {'show_size_chart': true}),
      );
      await tester.tap(find.byKey(const Key('product-size-chart')));
      await tester.pumpAndSettle();
      final cell = find.text('62.5');
      expect(cell, findsOneWidget);
      expect(
        find.ancestor(of: cell, matching: find.byType(InkWell)),
        findsNothing,
      );
      final route = ModalRoute.of(tester.element(cell));
      if (Theme.of(tester.element(cell)).platform == TargetPlatform.android) {
        expect(route?.transitionDuration, Duration.zero);
      }
      await tester.tap(find.text('One size'));
      await tester.pumpAndSettle();
      expect(find.text('62.5'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('product-size-chart')), findsOneWidget);
    },
  );

  for (final (ar, style) in [
    (true, 'tiles'),
    (false, 'tiles'),
    (true, 'chips'),
    (false, 'chips'),
  ]) {
    testWidgets(
      'photo before sizes, pinned size, valid stock selection ar=$ar $style',
      (tester) async {
        final product = CatalogProduct(
          id: 507345,
          name: ar
              ? 'تي شيرت بناتي شتوي بأكمام طويلة من القطن المبطن بالوبر من كيديا باللون الأبيض'
              : 'Long sleeve lined winter cotton T-shirt for girls in off white with an embroidered collar',
          slug: 'shirt',
          type: 'variable',
          prices: testMoney,
          attributes: const [
            CatalogProductAttribute(
              id: 1,
              name: 'المقاس',
              taxonomy: 'pa_المقاس',
              hasVariations: true,
              terms: [
                CatalogAttributeTerm(id: 11, name: 'صغير', slug: 's'),
                CatalogAttributeTerm(id: 12, name: 'متوسط', slug: 'm'),
              ],
            ),
            CatalogProductAttribute(
              id: 2,
              name: 'اللون',
              taxonomy: 'pa_color',
              hasVariations: true,
              terms: [CatalogAttributeTerm(id: 13, name: 'أحمر', slug: 'red')],
            ),
          ],
          variations: [
            for (final name in ['صغير', 'متوسط'])
              CatalogVariation(
                id: name == 'صغير' ? 71 : 72,
                isInStock: name == 'صغير',
                attributes: [
                  CatalogVariationAttribute(name: 'المقاس', value: name),
                  const CatalogVariationAttribute(name: 'اللون', value: 'أحمر'),
                ],
                image: CatalogImage(
                  source: Uri.parse('https://example.com/red.jpg'),
                ),
              ),
          ],
          sizeChart: CatalogSizeChart(
            columns: const [
              'عرض الكتف',
              'عرض الصدر',
              'طول الكم',
              'الطول الكلي',
            ],
            rows: [
              (size: 'صغير', values: ['27', '32', '34', '41']),
              (size: 'متوسط', values: ['28', '33', '37', '43']),
              for (var i = 0; i < 20; i++)
                (size: '${i}Y', values: ['28', '33', '37', '43']),
            ],
          ),
        );
        await pumpProduct(
          tester,
          ProductFakeCatalogRepository(
            product: product,
            variations: product.variations,
          ),
          productLayout('variations', {
            'show_size_chart': true,
            'style': style,
          }),
          locale: Locale(ar ? 'ar' : 'en'),
          surface: const Size(320, 650),
        );
        final color = find.byKey(const Key('product-option-pa_color-red'));
        final sizeHeading = find.text(ar ? 'المقاس' : 'Size');
        expect(find.text(ar ? 'اللون' : 'Color'), findsOneWidget);
        expect(
          tester.getBottomLeft(color).dy,
          lessThan(tester.getTopLeft(sizeHeading).dy),
        );
        final caption = find.byKey(
          const Key('product-color-name-pa_color-red'),
        );
        final sizeTile = find.byKey(const Key('product-option-pa_المقاس-s'));
        expect(tester.getSize(color), const Size.square(52));
        expect(tester.getSize(sizeTile), tester.getSize(color));
        RoundedRectangleBorder shapeOf(Finder tile) {
          final material = find.descendant(
            of: tile,
            matching: find.byType(Material),
          );
          return tester.widget<Material>(material.first).shape!
              as RoundedRectangleBorder;
        }

        expect(shapeOf(sizeTile).borderRadius, shapeOf(color).borderRadius);
        expect(tester.widget<Text>(caption).data, 'أحمر');
        expect(
          tester.getRect(caption).top,
          greaterThan(tester.getRect(color).bottom),
        );
        expect(
          tester.getRect(caption).bottom,
          lessThan(tester.getRect(sizeHeading).top),
        );
        await tester.tap(color);
        await tester.pumpAndSettle();
        final link = find.byKey(const Key('product-size-chart'));
        expect(find.text(ar ? 'جدول المقاسات' : 'Size chart'), findsOneWidget);
        final linkRect = tester.getRect(link);
        final arrow = tester.getRect(
          find.descendant(
            of: link,
            matching: find.byIcon(Icons.chevron_right_rounded),
          ),
        );
        expect(
          ar ? arrow.left : arrow.right,
          closeTo(ar ? linkRect.left : linkRect.right, 1),
        );
        expect(
          ar ? linkRect.left : 320 - linkRect.right,
          lessThanOrEqualTo(24),
        );
        await tester.tap(link);
        await tester.pumpAndSettle();
        final title = tester.widget<Text>(
          find.byKey(const Key('size-chart-title')),
        );
        expect(title.data, product.name);
        expect(title.maxLines, isNull);
        expect(title.style!.fontSize, lessThanOrEqualTo(15));
        final titleRect = tester.getRect(
          find.byKey(const Key('size-chart-title')),
        );
        expect(titleRect.height, greaterThan(2 * title.style!.fontSize! * 1.3));
        expect(
          titleRect.bottom,
          lessThan(
            tester.getTopLeft(find.byKey(const Key('size-chart-table'))).dy,
          ),
        );
        final pane = find.byKey(const Key('size-chart-measurements'));
        final pinned = find.byKey(const Key('size-chart-sizes'));
        final origin = tester.getTopLeft(pinned);
        expect(ar ? origin.dx > 160 : origin.dx < 160, isTrue);
        expect(
          tester.getSize(find.byType(ProductSizeChart)),
          const Size(320, 650),
        );
        expect(
          find.text(ar ? 'عرض الكتف (سم)' : 'Shoulder width (cm)'),
          findsOneWidget,
        );
        final first = tester.getTopLeft(find.text('27'));
        await tester.dragFrom(
          Offset(tester.getCenter(pane).dx, 250),
          Offset(ar ? 180 : -180, 0),
        );
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(pinned), origin);
        expect(tester.getTopLeft(find.text('27')), isNot(first));
        final start = Offset(tester.getCenter(pinned).dx, 250);
        await tester.dragFrom(start, const Offset(0, -180));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(pinned).dy, lessThan(origin.dy));
        await tester.dragFrom(start, const Offset(0, 700));
        await tester.pumpAndSettle();
        await tester.tap(find.text('متوسط'));
        await tester.pumpAndSettle();
        expect(find.byType(ProductSizeChart), findsOneWidget);
        await tester.tap(find.text('صغير'));
        await tester.pumpAndSettle();
        expect(find.byType(ProductSizeChart), findsNothing);
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<ProductSizeChart>(find.byType(ProductSizeChart))
              .selected,
          's',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('related products fill the section in six rows of two', (
    tester,
  ) async {
    final repository = ProductFakeCatalogRepository()
      ..relatedProducts = [
        simpleProduct,
        for (final id in [61, for (var id = 61; id <= 74; id++) id])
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
    expect(tester.widget<Text>(label).style!.fontSize, 18);
    expect(repository.relatedQueries.single.perPage, 12);
    final cards = find.byType(CatalogProductCard);
    expect(cards, findsNWidgets(12));
    expect(
      tester.widgetList<CatalogProductCard>(cards).map((c) => c.product.id),
      List.generate(12, (i) => i + 61),
    );
    for (final width in [320.0, 390.0, 430.0]) {
      await tester.binding.setSurfaceSize(Size(width, 1400));
      await tester.pumpAndSettle();
      final section = tester.getRect(title);
      for (var i = 0; i < 12; i += 2) {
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
    (name: 'اللون', taxonomy: 'pa_color', show: true, expected: true),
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
          sizeChart: const CatalogSizeChart(
            columns: ['عرض الكتف', 'الطول الكلي'],
            rows: [
              (size: 'Small', values: ['27', '41']),
            ],
          ),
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
          expect(find.text('Shoulder width (cm)'), findsOneWidget);
          expect(find.text('41'), findsOneWidget);
          expect(find.byType(Switch), findsNothing);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
