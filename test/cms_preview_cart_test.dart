import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/data/repositories/cms_preview_catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/cart/data/repositories/cms_preview_cart_repository.dart';

void main() {
  test('preview Discounts renders sale products only', () async {
    final catalog = CmsPreviewCatalogRepository(
      live: false,
      catalog: () async => {
        'categories': [],
        'products': [
          {'id': 42, 'name': 'Discounted', 'is_on_sale': true},
          {'id': 43, 'name': 'Regular price', 'is_on_sale': false},
        ],
      },
    );
    final sale = await catalog.getProducts(CatalogProductQuery(onSale: true));
    expect(sale.items.single.id, 42);
    final all = await catalog.getProducts(CatalogProductQuery());
    expect(all.items.map((product) => product.id), [42, 43]);
  });

  test(
    'preview basket keeps real catalog identity, quantities and totals across reads',
    () async {
      final catalog = CmsPreviewCatalogRepository(
        live: false,
        catalog: () async => {
          'categories': [],
          'products': [
            {
              'id': 42,
              'name': 'Gift set',
              'price_minor': '44000',
              'currency_code': 'EGP',
              'in_stock': true,
            },
          ],
        },
      );
      final basket = CmsPreviewCartRepository(catalog);
      expect((await basket.getCart()).itemsCount, 0);
      final added = await basket.addItem(productId: 42);
      expect(added.itemsCount, 1);
      expect(added.items.single.name, 'Gift set');
      expect((await basket.getCart()).items.single.productId, 42);
      final twice = await basket.addItem(productId: 42);
      expect(twice.itemsCount, 2);
      expect(twice.items.length, 1);
      expect(
        (await basket.updateItem(
          key: twice.items.single.key,
          quantity: 3,
        )).itemsCount,
        3,
      );
      expect((await basket.removeItem(twice.items.single.key)).isEmpty, true);
    },
  );
  test(
    'selected live variation remains available when added to preview basket',
    () async {
      final parent = {
        'id': 10,
        'name': 'Shirt',
        'type': 'variable',
        'is_in_stock': true,
        'is_purchasable': true,
        'prices': {
          'price': '1000',
          'currency_code': 'EGP',
          'currency_minor_unit': 2,
        },
        'variations': [
          {
            'id': 11,
            'attributes': [
              {'name': 'Size', 'value': 'M'},
            ],
          },
        ],
      };
      final variant = {
        'id': 11,
        'parent': 10,
        'name': 'Shirt - M',
        'type': 'variation',
        'is_in_stock': true,
        'is_purchasable': true,
        'extensions': {
          'mobishop_cms': {'global_unique_id': '0012345678905'},
        },
        'add_to_cart': {'maximum': 3},
        'prices': {
          'price': '1200',
          'currency_code': 'EGP',
          'currency_minor_unit': 2,
        },
      };
      final catalog = CmsPreviewCatalogRepository(
        live: true,
        revision: () => 1,
        changes: const Stream.empty(),
        catalog: () async => {'categories': []},
        fetchPage: (query) async => {
          'products': query['type'] == 'variation'
              ? [
                  {'store_api_product': variant},
                ]
              : query['include'] == '10'
              ? [
                  {'store_api_product': parent},
                ]
              : [],
        },
      );
      final selected = (await catalog.getVariations(10)).single;
      expect(selected.id, 11);
      expect(selected.ean, '0012345678905');
      expect(selected.maxPurchaseQuantity, 3);
      final basket = CmsPreviewCartRepository(catalog);
      final added = await basket.addItem(productId: 11);
      expect(added.items.single.productId, 11);
      expect(added.items.single.name, 'Shirt - M');
      expect(added.totals.priceMinor, '1200');
    },
  );
}
