import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_design_bundle58.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_category_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/home/data/models/home_block_model.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';

import 'app_design_fixture58.dart';

const appearance = <String, dynamic>{
  'view_all_position': 'top',
  'view_all_alignment': 'end',
  'view_all_style': 'outlined',
  'view_all_shape': 'rounded',
};
ProductGridBlock parse(Map<String, dynamic> data) =>
    HomeBlockModel.fromJson({
          'id': 'more-grid',
          'type': 'product_grid',
          'enabled': true,
          'data': {'items': <dynamic>[], ...data},
        })
        as ProductGridBlock;
List<String> values(ProductGridBlock block) => [
  block.viewAllPosition,
  block.viewAllAlignment,
  block.viewAllStyle,
  block.viewAllShape,
];

class Catalog implements CatalogRepository {
  final queries = <CatalogProductQuery>[];
  @override
  Future<CatalogPage<CatalogProduct>> getProducts(
    CatalogProductQuery query,
  ) async {
    queries.add(query);
    return CatalogPage(
      items: [
        CatalogProduct(
          id: 71,
          name: 'Fixture product',
          slug: 'fixture-product',
          type: 'simple',
          prices: const CatalogMoney(
            currencyCode: 'EGP',
            currencySymbol: 'EGP',
            currencyMinorUnit: 2,
            priceMinor: '2500',
          ),
          brands: query.brandIds
              .map(
                (id) => CatalogCategory(id: id, name: 'Brand', slug: 'brand'),
              )
              .toList(),
        ),
      ],
      page: query.page,
      perPage: query.perPage,
      totalItems: 1,
      totalPages: 1,
    );
  }

  @override
  Future<CatalogPage<CatalogCategory>> getCategories(
    CatalogCategoryQuery query,
  ) async => CatalogPage(
    items: const [],
    page: query.page,
    perPage: query.perPage,
    totalItems: 0,
    totalPages: 1,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('existing packets retain the original More appearance defaults', () {
    expect(values(parse({})), ['bottom', 'center', 'text', 'pill']);
    expect(parse({}).showViewAll, false);
  });
  for (final entry in <String, List<String>>{
    'view_all_position': ['top', 'bottom'],
    'view_all_alignment': ['start', 'center', 'end'],
    'view_all_style': ['text', 'filled', 'outlined'],
    'view_all_shape': ['rectangle', 'rounded', 'pill'],
  }.entries) {
    for (final choice in entry.value) {
      test(
        '${entry.key} accepts $choice without changing destination or source',
        () {
          final block = parse({
            entry.key: choice,
            'show_view_all': true,
            'source': 'brand',
            'catalog_query': {
              'kind': 'products',
              'mode': 'brand',
              'brand_id': 37,
              'limit': 8,
              'sort': 'newest',
            },
            'view_all_action': {'type': 'category', 'value': '84'},
          });
          expect(block.source, 'brand');
          expect(block.catalogQuery['brand_id'], 37);
          expect(block.viewAllAction?.type, 'category');
          expect(block.viewAllAction?.value, '84');
        },
      );
    }
    for (final enabled in [false, true]) {
      test(
        '${entry.key} rejects malformed present values even when More is $enabled',
        () {
          for (final bad in <Object?>[
            null,
            '',
            'invalid',
            ' top ',
            [],
            {},
            true,
            12,
          ]) {
            expect(
              () => parse({'show_view_all': enabled, entry.key: bad}),
              throwsFormatException,
              reason: '$bad',
            );
          }
        },
      );
    }
  }
  for (final platform in CommercePlatform.values) {
    for (final unified in [false, true]) {
      test(
        'saved More appearance survives bundle hydration $platform unified=$unified',
        () async {
          final fixture = appDesignFixture58();
          fixture['platform'] = platform == CommercePlatform.wooCommerce
              ? 'woocommerce'
              : platform.name;
          if (platform == CommercePlatform.shopify) {
            fixture['store_origin'] = 'https://more-fixture.myshopify.com';
          }
          final block = appDesignBlock58(fixture, 'saved-products');
          final data = appDesignMap58(block['data']);
          data.addAll({
            ...appearance,
            'show_view_all': true,
            'view_all_action': {'type': 'category', 'value': '84'},
          });
          if (unified) {
            data['catalog_settings'] = {
              'columns': 2,
              'products_per_page': 2,
              'pagination_mode': 'load_more',
            };
          }
          if (platform == CommercePlatform.wooCommerce) {
            block['catalog_query'] = {
              'kind': 'products',
              'mode': 'brand',
              'brand_id': 37,
              'limit': 8,
              'sort': 'newest',
            };
          }
          final bundle = AppDesignBundle58.fromEncoded(
            appDesignRawEncoded58(fixture),
            platform: platform,
            storeOrigin: Uri.parse(fixture['store_origin'] as String),
          );
          final catalog = Catalog();
          final home = await bundle.hydrateHome(catalog, locale: 'ar');
          final grid = home.blocks.whereType<ProductGridBlock>().single;
          expect(values(grid), ['top', 'end', 'outlined', 'rounded']);
          expect(grid.items.single.id, 71);
          expect(grid.viewAllAction?.type, 'category');
          expect(grid.viewAllAction?.value, '84');
          if (platform == CommercePlatform.wooCommerce) {
            expect(catalog.queries.single.brandIds, [37]);
            expect(grid.catalogQuery['brand_id'], 37);
          }
          if (unified) {
            expect(
              grid.catalogSettings!.keys,
              isNot(contains('view_all_shape')),
            );
          }
        },
      );
    }
  }
  test('bundled saved designs cannot conceal malformed More style fields', () {
    for (final key in appearance.keys) {
      final fixture = appDesignFixture58();
      appDesignMap58(appDesignBlock58(fixture, 'saved-products')['data'])[key] =
          [];
      expect(
        () => AppDesignBundle58.fromEncoded(
          appDesignRawEncoded58(fixture),
          platform: CommercePlatform.odoo,
          storeOrigin: Uri.parse(appDesignOrigin58),
        ),
        throwsFormatException,
      );
    }
  });
}
