import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobishop_store_app/features/brands/domain/entities/store_brand.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_filter_data.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_ui_controls.dart';
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_filter_sheet.dart';

import '../../wishlist/support/wishlist_test_data.dart';

class _ScopedRepository extends FakeWishlistCatalogRepository {
  _ScopedRepository()
    : super(
        onGetProducts: (_) async => catalogPage([
          const CatalogProduct(
            id: 1,
            name: 'Boots',
            slug: 'boots',
            type: 'variable',
            prices: wishlistMoney,
            isInStock: true,
            brands: [CatalogCategory(id: 11, name: 'Boot brand', slug: 'boot')],
          ),
          const CatalogProduct(
            id: 2,
            name: 'Sold out',
            slug: 'out',
            type: 'simple',
            prices: wishlistMoney,
            brands: [CatalogCategory(id: 12, name: 'Unavailable', slug: 'out')],
          ),
        ]),
      );
  final metadata = Completer<CatalogFilterData>();
  @override
  Future<CatalogFilterData> getFilterData(
    CatalogProductQuery query, {
    Iterable<String> attributeTaxonomies = const [],
  }) => metadata.future;
}

class _PagedBrands extends _ScopedRepository {
  @override
  Future<CatalogPage<CatalogProduct>> getProducts(
    CatalogProductQuery query,
  ) async {
    final first = await super.getProducts(query);
    return CatalogPage(
      items: first.items,
      page: 1,
      perPage: 2,
      totalItems: 4,
      totalPages: 2,
    );
  }

  @override
  Future<CatalogFilterData> getFilterData(
    CatalogProductQuery query, {
    Iterable<String> attributeTaxonomies = const [],
  }) async {
    if (query.attributes.isEmpty) {
      return const CatalogFilterData(availableBrandIds: {11, 12, 13});
    }
    expect(query.attributes.single.terms, contains('4y'));
    expect(query.tagIds, [42]);
    return const CatalogFilterData(availableBrandIds: {11, 13});
  }
}

const size = CatalogSizeOption(taxonomy: 'pa_المقاس', term: '4y', label: '4Y');
const color = CatalogSizeOption(
  taxonomy: 'pa_color',
  term: 'blue',
  label: 'Blue',
);
const tag = CatalogTagOption(id: 124, label: 'Trousers');
const options = CatalogFilterOptions(
  sizes: [size],
  colors: [color],
  tags: [tag],
);

Future<void> open(
  WidgetTester tester, {
  String language = 'en',
  double scale = 1,
  bool disableAnimations = false,
  bool showSizes = true,
  CatalogProductListController? source,
  CatalogProductFilters initial = const CatalogProductFilters(),
  Future<CatalogFilterOptions> Function()? load,
  ValueChanged<CatalogProductFilters?>? result,
  ValueNotifier<Map<String, dynamic>>? controls,
}) async {
  tester.view.physicalSize = const Size(320, 850);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(language),
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: disableAnimations,
        ),
        child: controls == null
            ? child!
            : ValueListenableBuilder<Map<String, dynamic>>(
                valueListenable: controls,
                builder: (context, values, _) => AppUiControlsScope(
                  controls: AppUiControls.fromJson(values),
                  child: child!,
                ),
              ),
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            child: const Text('Open'),
            onPressed: () async {
              final value = await CatalogProductFilterSheet.show(
                context,
                initialFilters: initial,
                currencyMinorUnit: 2,
                minimumAvailableMinor: '100',
                maximumAvailableMinor: '100000',
                brands: const [],
                brandSource: source,
                sidePanel: true,
                showSizes: showSizes,
                loadOptions: load ?? () async => options,
              );
              result?.call(value);
            },
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  const globalOptions = CatalogFilterOptions(
    brands: [
      StoreBrand(id: 12, name: 'Unavailable', slug: 'out'),
      StoreBrand(id: 13, name: 'Another page', slug: 'next'),
    ],
  );
  testWidgets('selected size scopes brands beyond page one', (tester) async {
    final source = CatalogProductListController(
      _PagedBrands(),
      request: const CatalogProductListRequest(
        tagId: 42,
        initialFilters: CatalogProductFilters(sizes: [size]),
      ),
    );
    addTearDown(source.dispose);
    await source.loadInitial();
    await open(
      tester,
      source: source,
      initial: source.state.filters,
      load: () async => globalOptions,
    );
    await tester.pumpAndSettle();
    final items = tester
        .widget<DropdownButton<int?>>(
          find.descendant(
            of: find.byKey(const Key('catalog-brand-filter')),
            matching: find.byType(DropdownButton<int?>),
          ),
        )
        .items!;
    expect(items.map((e) => e.value), unorderedEquals([null, 11, 13]));
  });

  testWidgets('tag shows stocked brands then uses late counts across pages', (
    tester,
  ) async {
    final repo = _ScopedRepository();
    final source = CatalogProductListController(
      repo,
      request: const CatalogProductListRequest(tagId: 1107),
    );
    addTearDown(source.dispose);
    await source.loadInitial();
    await open(tester, source: source, load: () async => globalOptions);
    final dropdown = find.byKey(const Key('catalog-brand-filter'));
    List<int?> choices() => tester
        .widget<DropdownButton<int?>>(
          find.descendant(
            of: dropdown,
            matching: find.byType(DropdownButton<int?>),
          ),
        )
        .items!
        .map((e) => e.value)
        .toList();
    expect(choices(), [null, 11]);
    await tester.enterText(find.byKey(const Key('catalog-minimum-price')), '8');
    repo.metadata.complete(
      const CatalogFilterData(availableBrandIds: {11, 13}),
    );
    await tester.pumpAndSettle();
    expect(choices(), [null, 13, 11]);
    expect(find.text('8'), findsOneWidget);
  });

  testWidgets(
    'empty counts suppress global and product brands while preserving reset',
    (tester) async {
      final repo = _ScopedRepository();
      repo.metadata.complete(const CatalogFilterData(availableBrandIds: {}));
      final source = CatalogProductListController(
        repo,
        request: const CatalogProductListRequest(categoryId: 42),
      );
      addTearDown(source.dispose);
      await source.loadInitial();
      await open(tester, source: source, load: () async => globalOptions);
      expect(find.byKey(const Key('catalog-brand-filter')), findsNothing);
      await tap(tester, find.byIcon(Icons.close));
      CatalogProductFilters? result;
      await open(
        tester,
        source: source,
        load: () async => globalOptions,
        initial: const CatalogProductFilters(
          brandId: 11,
          brandLabel: 'Boot brand',
        ),
        result: (filters) => result = filters,
      );
      expect(find.text('Boot brand'), findsOneWidget);
      await tap(tester, find.text('Reset'));
      expect(result?.hasBrand, isFalse);
    },
  );

  testWidgets('filter panel opens quickly and respects reduced motion', (
    tester,
  ) async {
    for (final reduce in [false, true]) {
      await open(tester, disableAnimations: reduce);
      final sheet = find.byType(CatalogProductFilterSheet);
      final route = ModalRoute.of(tester.element(sheet))!;
      expect(
        route.transitionDuration,
        reduce ? Duration.zero : const Duration(milliseconds: 100),
      );
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    }
  });

  testWidgets(
    'late filter metadata exposes selectable brand and keeps its exact id',
    (tester) async {
      CatalogProductFilters? submitted;
      await open(
        tester,
        load: () async => CatalogFilterOptions.fromJson({
          'brands': [
            {'id': 17, 'name': 'Kids brand', 'slug': 'kids'},
          ],
        }),
        result: (value) => submitted = value,
      );
      await tester.tap(find.byKey(const Key('catalog-brand-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kids brand').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Apply'));
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(submitted?.brandId, 17);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'published filter appearance and rollback retain entered prices and choices',
    (tester) async {
      final controls = ValueNotifier<Map<String, dynamic>>({});
      addTearDown(controls.dispose);
      await open(tester, controls: controls);
      await tap(tester, find.text('Size'));
      await tap(tester, find.widgetWithText(FilterChip, '4Y'));
      await tester.ensureVisible(
        find.byKey(const Key('catalog-minimum-price')),
      );
      await tester.enterText(
        find.byKey(const Key('catalog-minimum-price')),
        '15',
      );
      controls.value = {
        'filters_width_fraction': .85,
        'filters_side_padding': 24,
        'filters_panel_radius': 25,
        'filters_title_size': 23,
        'filters_option_size': 17,
        'filters_chip_gap': 12,
        'filters_chip_radius': 0,
        'filters_button_height': 60,
        'filters_button_radius': 11,
        'filters_button_font_size': 18,
      };
      await tester.pumpAndSettle();
      final panel = find.byType(CatalogProductFilterSheet);
      final material = find
          .ancestor(of: panel, matching: find.byType(Material))
          .first;
      expect(
        tester.widget<Material>(material).borderRadius,
        const BorderRadius.horizontal(left: Radius.circular(25)),
      );
      final title = find.text('Filters');
      expect(tester.widget<Text>(title).style?.fontSize, 23);
      expect(tester.getTopLeft(title).dx - tester.getTopLeft(panel).dx, 24);
      final sizeChip = find.widgetWithText(FilterChip, '4Y');
      expect(tester.widget<FilterChip>(sizeChip).labelStyle?.fontSize, 17);
      final wrap = tester.widget<Wrap>(
        find.ancestor(of: sizeChip, matching: find.byType(Wrap)).first,
      );
      expect((wrap.spacing, wrap.runSpacing), (12, 12));
      final apply = find.byType(FilledButton);
      final style = tester.widget<FilledButton>(apply).style!;
      expect(tester.getSize(apply).height, 60);
      expect(style.textStyle!.resolve({})?.fontSize, 18);
      expect(
        (style.shape!.resolve({}) as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(11),
      );
      BorderRadiusGeometry chipRadius() =>
          (tester
                      .widget<FilterChip>(find.widgetWithText(FilterChip, '4Y'))
                      .shape
                  as RoundedRectangleBorder)
              .borderRadius;
      expect(chipRadius(), BorderRadius.zero);
      expect(
        tester.getSize(find.byType(CatalogProductFilterSheet)).width,
        closeTo(272, .1),
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('catalog-minimum-price')),
            )
            .controller!
            .text,
        '15',
      );
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, '4Y'))
            .selected,
        true,
      );
      controls.value = {'filters_chip_radius': 24};
      await tester.pumpAndSettle();
      expect(chipRadius(), BorderRadius.circular(24));
      controls.value = {};
      await tester.pumpAndSettle();
      expect(chipRadius(), BorderRadius.circular(6));
      expect(
        tester.getSize(find.byType(CatalogProductFilterSheet)).width,
        closeTo(240, .1),
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('catalog-minimum-price')),
            )
            .controller!
            .text,
        '15',
      );
      expect(tester.takeException(), isNull);
    },
  );
  for (final language in ['en', 'ar']) {
    testWidgets(
      'narrow $language filters show full price labels at large text',
      (tester) async {
        await open(tester, language: language, scale: 1.8);
        await tester.ensureVisible(
          find.byKey(const Key('catalog-maximum-price')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final minimum = tester.widget<TextFormField>(
          find.byKey(const Key('catalog-minimum-price')),
        );
        expect(minimum.controller, isNotNull);
      },
    );
  }
  testWidgets(
    'applies server tag ids, size and color with exact price minors',
    (tester) async {
      CatalogProductFilters? result;
      await open(tester, result: (v) => result = v);
      await tap(tester, find.text('Size'));
      await tap(tester, find.text('4Y'));
      await tap(tester, find.text('Color'));
      await tap(tester, find.text('Blue'));
      await tap(tester, find.text('Product types'));
      await tap(tester, find.text('Trousers'));
      await tester.ensureVisible(
        find.byKey(const Key('catalog-minimum-price')),
      );
      await tester.enterText(
        find.byKey(const Key('catalog-minimum-price')),
        '12.34',
      );
      await tap(tester, find.text('Apply'));
      expect(result?.tags, const [tag]);
      expect(result?.sizes, const [size]);
      expect(result?.colors, const [color]);
      expect(result?.minimumPriceMinor, '1234');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('failed optional metadata retries without losing edits', (
    tester,
  ) async {
    var calls = 0;
    await open(
      tester,
      load: () async {
        calls++;
        if (calls == 1) throw StateError('offline');
        return options;
      },
    );
    expect(find.text('Try again'), findsOneWidget);
    await tap(tester, find.text('Try again'));
    expect(calls, 2);
    expect(find.text('Product types'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });
  testWidgets(
    'disabled size control stays hidden even when source supplies terms',
    (tester) async {
      await open(tester, showSizes: false);
      expect(find.text('Size'), findsNothing);
      expect(find.text('Color'), findsOneWidget);
    },
  );
  testWidgets('reset clears all controls including tag and attributes', (
    tester,
  ) async {
    CatalogProductFilters? result;
    await open(
      tester,
      initial: const CatalogProductFilters(
        onSaleOnly: true,
        tags: [tag],
        sizes: [size],
        colors: [color],
      ),
      result: (v) => result = v,
    );
    await tap(tester, find.text('Reset'));
    expect(result?.isEmpty, true);
  });
  testWidgets('closing leaves the original filters unchanged', (tester) async {
    CatalogProductFilters? result = const CatalogProductFilters(
      onSaleOnly: true,
    );
    await open(tester, result: (v) => result = v);
    await tap(tester, find.text('Product types'));
    await tap(tester, find.text('Trousers'));
    await tap(tester, find.byIcon(Icons.close));
    expect(result, isNull);
  });
}
