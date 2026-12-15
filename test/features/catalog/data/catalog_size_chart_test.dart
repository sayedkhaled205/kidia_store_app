import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_product_model.dart';
import 'package:mobishop_store_app/features/catalog/data/repositories/cms_preview_catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';

const _chart = {
  'unit': 'cm',
  'columns': ['عرض الصدر', 'طول الكم', 'الطول الكلي'],
  'rows': [
    {
      'size': '4Y',
      'values': ['32', '', '41'],
    },
    {
      'size': '5Y',
      'values': ['33.5', null, ' '],
    },
    {
      'size': '6Y',
      'values': ['', '', ''],
    },
    {
      'size': '7Y',
      'values': ['', '', '46–47'],
    },
  ],
};

Map<String, dynamic> _product(Object? chart) => {
  'id': 32,
  'name': 'Top',
  'extensions': {'kidia_size_chart': chart},
};

void main() {
  test('merchant charts do not opt into a store-specific revisions file', () {
    final standard = CatalogProductModel.fromJson({
      ..._product(null),
      'extensions': {'woomobile_size_chart': _chart},
    }).toEntity();
    expect(standard.hasSizeGuideService, isTrue);
    expect(standard.hasSizeGuideRevisionFile, isFalse);
    expect(standard.sizeChart!.rows.first.values, ['32', '41']);
    final legacy = CatalogProductModel.fromJson(_product(_chart)).toEntity();
    expect(legacy.hasSizeGuideRevisionFile, isTrue);
    final disabled = CatalogProductModel.fromJson({
      ..._product(null),
      'extensions': {'woomobile_size_chart': null, 'kidia_size_chart': _chart},
    }).toEntity();
    expect(disabled.hasSizeGuideService, isTrue);
    expect(disabled.hasSizeGuideRevisionFile, isFalse);
    expect(disabled.sizeChart, isNull);
    final plain = CatalogProductModel.fromJson({'id': 68}).toEntity();
    expect(plain.hasSizeGuideService, isFalse);
    expect(plain.hasSizeGuideRevisionFile, isFalse);
  });

  test(
    'Store API measurements keep their headings and empty cells aligned',
    () {
      final product = CatalogProductModel.fromJson(_product(_chart)).toEntity();
      final chart = product.sizeChart!;
      expect(chart.columns, ['عرض الصدر', 'الطول الكلي']);
      expect(chart.rows.map((r) => r.size), ['4Y', '5Y', '7Y']);
      expect(chart.rows[0].values, ['32', '41']);
      expect(chart.rows[1].values, ['33.5', '']);
      expect(chart.rows[2].values, ['', '46–47']);
    },
  );

  test('absent, malformed, empty or non-cm charts never block the product', () {
    for (final raw in [
      null,
      false,
      12,
      'invalid',
      [],
      {},
      {..._chart, 'unit': 'in'},
      {
        ..._chart,
        'columns': [''],
      },
      {
        ..._chart,
        'columns': [1, 2, 3],
      },
      {..._chart, 'rows': []},
      {
        ..._chart,
        'rows': [
          {
            'size': '  ',
            'values': ['32', '41'],
          },
          {
            'size': '3Y',
            'values': [' ', null, false],
          },
          {
            'size': '4Y',
            'values': [[], {}, '—'],
          },
          {'size': '5Y', 'values': '32'},
          {
            'size': '6Y',
            'values': ['32', '41', '', '23'],
          },
          {
            'size': '7Y',
            'values': ['14 inches', 'wrong3', '-2'],
          },
        ],
      },
    ]) {
      final product = CatalogProductModel.fromJson(_product(raw)).toEntity();
      expect(product.name, 'Top');
      expect(product.sizeChart, isNull, reason: '$raw');
    }
  });

  test(
    'live builder receives the same chart and clears it on revision',
    () async {
      int revision = 0, calls = 0;
      final repo = CmsPreviewCatalogRepository(
        live: true,
        revision: () => revision,
        catalog: () async => {},
        fetchPage: (query) async {
          calls++;
          return {
            'products': [
              {'store_api_product': _product(revision == 0 ? _chart : null)},
            ],
          };
        },
      );
      await repo.getProducts(CatalogProductQuery());
      expect((await repo.getProduct(32)).sizeChart!.rows.first.values, [
        '32',
        '41',
      ]);
      expect(calls, 1);
      revision++;
      expect((await repo.getProduct(32)).sizeChart, isNull);
      expect(calls, 2);
    },
  );
}
