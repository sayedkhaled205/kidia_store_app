import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_design_bundle58.dart';
import 'package:mobishop_store_app/core/app_design/app_design_hydration58.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_category_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';

import 'app_design_fixture58.dart';

Map<String, dynamic> _query({Object? brand = 37}) => {
  'kind': 'products',
  'mode': 'brand',
  'brand_id': brand,
  'limit': 8,
  'sort': 'newest',
};

Map<String, dynamic> _fixture({
  CommercePlatform platform = CommercePlatform.wooCommerce,
}) {
  final fixture = appDesignFixture58()
    ..['platform'] = platform == CommercePlatform.wooCommerce
        ? 'woocommerce'
        : platform.name;
  if (platform == CommercePlatform.shopify) {
    fixture['store_origin'] = 'https://brand-fixture.myshopify.com';
  }
  appDesignBlock58(fixture, 'saved-products')['catalog_query'] = _query();
  appDesignMap58(
    appDesignBlock58(fixture, 'saved-products')['data'],
  )['view_all_action'] = {
    'type': 'brand',
    'value': '37',
  };
  return fixture;
}

AppDesignBundle58 _parse(
  Map<String, dynamic> fixture, {
  CommercePlatform platform = CommercePlatform.wooCommerce,
}) => AppDesignBundle58.fromEncoded(
  appDesignRawEncoded58(fixture),
  platform: platform,
  storeOrigin: Uri.parse(fixture['store_origin'] as String),
);

CatalogProduct _product(int id, {int? brand}) => CatalogProduct(
  id: id,
  name: 'Product $id',
  slug: 'product-$id',
  type: 'simple',
  prices: const CatalogMoney(
    currencyCode: 'EGP',
    currencySymbol: 'EGP',
    currencyMinorUnit: 2,
    priceMinor: '2500',
  ),
  brands: brand == null
      ? const []
      : [
          CatalogCategory(
            id: brand,
            name: 'Brand $brand',
            slug: 'brand-$brand',
          ),
        ],
);

class _Catalog implements CatalogRepository {
  final queries = <CatalogProductQuery>[];
  List<CatalogProduct> Function(CatalogProductQuery) products = (query) => [
    _product(71, brand: query.brandIds.single),
  ];
  @override
  Future<CatalogPage<CatalogProduct>> getProducts(
    CatalogProductQuery query,
  ) async {
    queries.add(query);
    return CatalogPage(
      items: products(query),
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
  test(
    'Woo brand source passes its exact ID to hydration and preserves More',
    () async {
      final repository = _Catalog();
      final home = await _parse(
        _fixture(),
      ).hydrateHome(repository, locale: 'ar');
      final grid = home.blocks.whereType<ProductGridBlock>().single;
      expect(repository.queries.single.brandIds, [37]);
      expect(repository.queries.single.toStoreApiQuery()['brand'], '37');
      expect(repository.queries.single.categoryIds, isEmpty);
      expect(repository.queries.single.sort, CatalogSort.newest);
      expect(grid.source, 'brand');
      expect(grid.catalogQuery, _query());
      expect(grid.items.single.id, 71);
      expect(grid.viewAllAction?.type, 'brand');
      expect(grid.viewAllAction?.value, '37');
    },
  );

  test(
    'brand hydration preserves an explicitly chosen More destination',
    () async {
      final fixture = _fixture();
      appDesignMap58(
        appDesignBlock58(fixture, 'saved-products')['data'],
      )['view_all_action'] = {
        'type': 'category',
        'value': '84',
      };
      final repository = _Catalog();
      final home = await _parse(fixture).hydrateHome(repository, locale: 'ar');
      final grid = home.blocks.whereType<ProductGridBlock>().single;
      expect(repository.queries.single.brandIds, [37]);
      expect(grid.viewAllAction?.type, 'category');
      expect(grid.viewAllAction?.value, '84');
    },
  );

  for (final platform in [CommercePlatform.odoo, CommercePlatform.shopify]) {
    test(
      'brand selector is rejected for $platform even with a matching store binding',
      () {
        final supported = _fixture(platform: platform);
        appDesignBlock58(supported, 'saved-products')['catalog_query'] = {
          'kind': 'products',
          'mode': 'latest',
          'limit': 8,
          'sort': 'newest',
        };
        expect(() => _parse(supported, platform: platform), returnsNormally);
        expect(
          () => _parse(_fixture(platform: platform), platform: platform),
          throwsFormatException,
        );
      },
    );
  }
  test('brand design cannot be reused for another store origin', () {
    expect(
      () => AppDesignBundle58.fromEncoded(
        appDesignRawEncoded58(_fixture()),
        platform: CommercePlatform.wooCommerce,
        storeOrigin: Uri.parse('https://another-store.example'),
      ),
      throwsFormatException,
    );
  });
  for (final id in <Object?>[
    null,
    0,
    -1,
    37.5,
    '37',
    true,
    <int>[37],
    <String, int>{'id': 37},
  ]) {
    test('brand ID must remain a positive typed integer: $id', () {
      expect(
        () => validateCatalogQuery58(_query(brand: id), categories: false),
        throwsFormatException,
      );
    });
  }
  test(
    'missing brand ID and conflicting or unknown selector keys fail closed',
    () {
      for (final query in [
        _query()..remove('brand_id'),
        _query()..['category_id'] = 9,
        _query()..['brand_ids'] = [37],
        _query()..['search'] = 'unrelated',
        _query()..['sort'] = 'name',
        _query()..remove('sort'),
        _query()..['kind'] = 'categories',
      ]) {
        expect(
          () => validateCatalogQuery58(query, categories: false),
          throwsFormatException,
          reason: '$query',
        );
      }
      expect(
        () => validateCatalogQuery58(_query(), categories: true),
        throwsFormatException,
      );
    },
  );
  test('brand_id cannot silently attach itself to a nonbrand query', () {
    for (final mode in [
      'all',
      'latest',
      'featured',
      'on_sale',
      'best_selling',
      'top_rated',
      'category',
      'ids',
      'search',
    ]) {
      expect(
        () => validateCatalogQuery58({
          ..._query(),
          'mode': mode,
        }, categories: false),
        throwsFormatException,
        reason: mode,
      );
    }
  });
  test('the bundle never ignores a brand selector placed in product data', () {
    for (final branded in [true, false]) {
      final fixture = branded ? _fixture() : appDesignFixture58()
        ..['platform'] = 'woocommerce';
      appDesignMap58(
        appDesignBlock58(fixture, 'saved-products')['data'],
      )['brand_id'] = 37;
      expect(() => _parse(fixture), throwsFormatException);
    }
  });
  test('malformed brand selector starts no repository reads', () async {
    final repository = _Catalog();
    final fixture = _fixture();
    appDesignBlock58(fixture, 'saved-products')['catalog_query'] = _query(
      brand: null,
    );
    await expectLater(
      hydrateSavedHome58(
        appDesignMap58(fixture['home']),
        repository,
        locale: 'ar',
      ),
      throwsFormatException,
    );
    expect(repository.queries, isEmpty);
  });
  test(
    'different brand sections do not coalesce into the same catalog read',
    () async {
      final fixture = _fixture();
      final second =
          jsonDecode(jsonEncode(appDesignBlock58(fixture, 'saved-products')))
              as Map<String, dynamic>;
      second['id'] = 'other-brand';
      second['catalog_query'] = _query(brand: 38);
      (appDesignMap58(fixture['home'])['blocks'] as List).add(second);
      final repository = _Catalog()
        ..products = (query) => [
          _product(query.brandIds.single, brand: query.brandIds.single),
        ];
      final home = await _parse(fixture).hydrateHome(repository, locale: 'ar');
      expect(repository.queries.map((query) => query.brandIds.single), [
        37,
        38,
      ]);
      expect(
        home.blocks.whereType<ProductGridBlock>().map(
          (grid) => grid.items.single.id,
        ),
        [37, 38],
      );
    },
  );
  for (final responseBrand in <int?>[null, 38]) {
    test(
      'unfiltered or foreign-brand results are rejected, not shown: $responseBrand',
      () async {
        final repository = _Catalog()
          ..products = (_) => [_product(71, brand: responseBrand)];
        await expectLater(
          _parse(_fixture()).hydrateHome(repository, locale: 'ar'),
          throwsFormatException,
        );
        expect(repository.queries.single.brandIds, [37]);
      },
    );
  }
  test(
    'an empty brand response stays empty with its filter and no all-products retry',
    () async {
      final repository = _Catalog()..products = (_) => [];
      final home = await _parse(
        _fixture(),
      ).hydrateHome(repository, locale: 'ar');
      final grid = home.blocks.whereType<ProductGridBlock>().single;
      expect(grid.items, isEmpty);
      expect(grid.catalogQuery['brand_id'], 37);
      expect(repository.queries.length, 1);
    },
  );
  test(
    'existing nonbrand design bytes and query parameters remain unchanged',
    () async {
      final fixture = appDesignFixture58();
      final before = appDesignRawEncoded58(fixture);
      final repository = _Catalog()..products = (_) => [_product(71)];
      final bundle = _parse(fixture..['platform'] = 'woocommerce');
      await bundle.hydrateHome(repository, locale: 'ar');
      expect(repository.queries.single.brandIds, isEmpty);
      expect(
        repository.queries.single.toStoreApiQuery().containsKey('brand'),
        isFalse,
      );
      fixture['platform'] = 'odoo';
      expect(appDesignRawEncoded58(fixture), before);
    },
  );
}
