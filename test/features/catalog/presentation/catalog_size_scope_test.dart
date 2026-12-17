import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_filter_data.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_size_sheet.dart';

const pink = CatalogSizeOption(
  taxonomy: 'pa_color',
  term: 'pink',
  label: 'Pink',
);
const yellow = CatalogSizeOption(
  taxonomy: 'pa_color',
  term: 'yellow',
  label: 'Yellow',
);

class _Boots implements CatalogRepository {
  final queries = <CatalogProductQuery>[];
  @override
  Future<CatalogPage<CatalogProduct>> getProducts(
    CatalogProductQuery query,
  ) async => const CatalogPage(
    items: [],
    page: 1,
    perPage: 20,
    totalItems: 0,
    totalPages: 0,
  );

  @override
  Future<CatalogFilterData> getFilterData(
    CatalogProductQuery query, {
    Iterable<String> attributeTaxonomies = const [],
  }) async {
    queries.add(query);
    final colors = query.attributes.expand((a) => a.terms).toSet();
    final available = colors.isEmpty
        ? [15, 16, 17, 18, 19]
        : colors.contains('yellow')
        ? [16, 17, 18]
        : [17];
    return CatalogFilterData(
      availableSizes: [
        for (final size in available)
          CatalogSizeOption(taxonomy: 'pa_size', term: '$size', label: '$size'),
      ],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'scope by a color, see union, cancel or apply without losing the tag',
    (tester) async {
      final repo = _Boots();
      final controller = CatalogProductListController(
        repo,
        request: const CatalogProductListRequest(
          tagId: 42,
          initialFilters: CatalogProductFilters(brandId: 5, colors: [pink]),
        ),
      );
      addTearDown(controller.dispose);
      await controller.loadInitial();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                child: const Text('Size'),
                onPressed: () async {
                  final pick = await CatalogSizeSheet.show(
                    context,
                    options: controller.state.availableSizes,
                    selectedFilters: controller.state.filters,
                    sizeOptionsSource: controller,
                  );
                  if (pick != null) {
                    await controller.applySizes(
                      pick.options,
                      clearColors: pick.clearColors,
                    );
                  }
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> expand() async {
        await tester.tap(find.text('Size'));
        await tester.pumpAndSettle();
        expect(find.text('17'), findsOneWidget);
        expect(find.text('Pink'), findsOneWidget);
        expect(find.text('18'), findsNothing);
        await tester.tap(find.byKey(const Key('catalog-size-all-colors')));
        await tester.pumpAndSettle();
        for (final s in [15, 16, 17, 18, 19]) {
          expect(find.text('$s'), findsOneWidget);
        }
        expect(repo.queries.last.tagIds, [42]);
        expect(repo.queries.last.brandIds, [5]);
        expect(repo.queries.last.attributes, isEmpty);
        expect(controller.state.filters.colors, [pink]);
      }

      await expand();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(controller.state.filters.colors, [pink]);
      await expand();
      await tester.tap(find.text('18'));
      await tester.tap(find.byKey(const Key('catalog-size-apply')));
      await tester.pumpAndSettle();
      expect(controller.state.filters.colors, isEmpty);
      expect(controller.state.filters.sizes.single.term, '18');
      expect(controller.state.filters.brandId, 5);
      await controller.applyColors([yellow]);
      await tester.pumpAndSettle();
      expect(controller.state.availableSizes.map((s) => s.label), [
        '16',
        '17',
        '18',
      ]);
    },
  );
}
