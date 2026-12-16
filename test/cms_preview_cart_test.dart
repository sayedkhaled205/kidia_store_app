import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/data/repositories/cms_preview_catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/cart/data/repositories/cms_preview_cart_repository.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_error.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_item.dart';
import 'package:mobishop_store_app/features/cart/domain/repositories/cart_repository.dart';

final _invalidQuantity = isA<CartRepositoryException>().having(
  (error) => error.kind,
  'kind',
  CartFailureKind.invalidInput,
);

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
      await expectLater(
        basket.addItem(productId: 42, quantity: 1000),
        throwsA(_invalidQuantity),
      );
    },
  );
  test(
    'preview basket enforces selected variation stock on every quantity write',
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
      var revision = 1;
      final queries = <Map<String, dynamic>>[];
      final catalog = CmsPreviewCatalogRepository(
        live: true,
        revision: () => revision,
        changes: const Stream.empty(),
        catalog: () async => {'categories': []},
        fetchPage: (query) async {
          queries.add(query);
          return {
            'products': query['type'] == 'variation'
                ? [
                    {'store_api_product': variant},
                  ]
                : query['include'] == '10'
                ? [
                    {'store_api_product': parent},
                  ]
                : [],
          };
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
      expect(added.items.single.quantityLimits.maximum, 3);
      await expectLater(
        basket.addItem(productId: 10),
        throwsA(_invalidQuantity),
      );
      final key = added.items.single.key;
      final atLimit = await basket.addItem(productId: 11, quantity: 2);
      expect(atLimit.itemsCount, 3);
      expect(atLimit.items.single.quantityLimits.accepts(4), isFalse);
      await expectLater(
        basket.addItem(productId: 11),
        throwsA(_invalidQuantity),
      );
      await expectLater(
        basket.updateItem(key: key, quantity: 19),
        throwsA(_invalidQuantity),
      );
      expect((await basket.getCart()).itemsCount, 3);
      await basket.updateItem(key: key, quantity: 2);

      const anotherLine = [CartItemVariation(attribute: 'Size', value: 'M')];
      final split = await basket.addItem(productId: 11, variation: anotherLine);
      expect(split.items.map((item) => item.quantityLimits.maximum), [2, 1]);
      await expectLater(
        basket.updateItem(key: key, quantity: 3),
        throwsA(_invalidQuantity),
      );
      await basket.removeItem(split.items.last.key);

      revision++;
      variant['add_to_cart'] = {'maximum': 1};
      await expectLater(
        basket.updateItem(key: key, quantity: 2),
        throwsA(
          _invalidQuantity.having(
            (error) => error.serverCart?.items.single.quantityLimits.maximum,
            'refreshed preview limit',
            1,
          ),
        ),
      );
      expect(queries.last['type'], 'variation');
      expect(queries.last['include'], '11');
      expect((await basket.getCart()).itemsCount, 2);
      final reduced = await basket.updateItem(key: key, quantity: 1);
      expect(reduced.itemsCount, 1);
      expect(reduced.items.single.quantityLimits.accepts(2), isFalse);
      revision++;
      variant['is_in_stock'] = false;
      await expectLater(
        basket.updateItem(key: key, quantity: 1),
        throwsA(
          _invalidQuantity.having(
            (error) => error.serverCart?.items.single.quantityLimits.editable,
            'unavailable quantity is not editable',
            false,
          ),
        ),
      );
      expect((await basket.removeItem(key)).items, isEmpty);
    },
  );

  test(
    'preview basket respects sold individually and unavailable products',
    () async {
      final product = {
        'id': 42,
        'name': 'Gift set',
        'type': 'simple',
        'is_in_stock': true,
        'is_purchasable': true,
        'sold_individually': true,
        'add_to_cart': {'maximum': 8},
        'prices': {'price': '1000', 'currency_code': 'EGP'},
      };
      var revision = 1;
      final catalog = CmsPreviewCatalogRepository(
        live: true,
        revision: () => revision,
        catalog: () async => {'categories': []},
        fetchPage: (_) async => {
          'products': [
            {'store_api_product': product},
          ],
        },
      );
      final basket = CmsPreviewCartRepository(catalog);
      final first = await basket.addItem(productId: 42);
      expect(first.items.single.quantityLimits.maximum, 1);
      await expectLater(
        basket.addItem(productId: 42),
        throwsA(_invalidQuantity),
      );
      await basket.removeItem(first.items.single.key);

      revision++;
      product['is_in_stock'] = false;
      await expectLater(
        basket.addItem(productId: 42),
        throwsA(_invalidQuantity),
      );
      revision++;
      product['is_in_stock'] = true;
      product['is_purchasable'] = false;
      await expectLater(
        basket.addItem(productId: 42),
        throwsA(_invalidQuantity),
      );
      expect((await basket.getCart()).items, isEmpty);
    },
  );

  test(
    'a pending quantity update cannot recreate a removed preview item',
    () async {
      const result = {
        'products': [
          {
            'store_api_product': {
              'id': 42,
              'name': 'Gift set',
              'type': 'simple',
              'is_in_stock': true,
              'is_purchasable': true,
              'add_to_cart': {'maximum': 9999},
              'prices': {'price': '1000', 'currency_code': 'EGP'},
            },
          },
        ],
      };
      var revision = 1;
      final read = Completer<Map<String, dynamic>>();
      final catalog = CmsPreviewCatalogRepository(
        live: true,
        revision: () => revision,
        catalog: () async => {'categories': []},
        fetchPage: (_) async => revision == 1 ? result : await read.future,
      );
      final basket = CmsPreviewCartRepository(catalog);
      final first = (await basket.addItem(productId: 42)).items.single;
      expect(first.quantityLimits.maximum, 999);

      revision++;
      final update = expectLater(
        basket.updateItem(key: first.key, quantity: 2),
        throwsA(
          isA<CartRepositoryException>().having(
            (error) => error.kind,
            'kind',
            CartFailureKind.notFound,
          ),
        ),
      );
      await basket.removeItem(first.key);
      read.complete(result);
      await update;
      expect((await basket.getCart()).items, isEmpty);
    },
  );

  test('an old variation response cannot overwrite a new catalog', () async {
    var revision = 1;
    final started = Completer<void>();
    final delayed = Completer<Map<String, dynamic>>();
    Map<String, dynamic> page(int id, int maximum) => {
      'products': [
        {
          'store_api_product': {
            'id': id,
            'name': 'Option',
            'type': id == 10 ? 'variable' : 'variation',
            'is_in_stock': true,
            'is_purchasable': true,
            'prices': {'price': '1500', 'currency_code': 'USD'},
            'add_to_cart': {'maximum': maximum},
            if (id == 10)
              'variations': [
                {'id': 11, 'attributes': []},
              ],
          },
        },
      ],
    };
    final catalog = CmsPreviewCatalogRepository(
      live: true,
      revision: () => revision,
      catalog: () async => {'categories': []},
      fetchPage: (query) async {
        if (query['include'] == '10') return page(10, 8);
        if (revision == 1) {
          started.complete();
          return delayed.future;
        }
        return page(11, 1);
      },
    );

    final old = catalog.getVariations(10);
    await started.future.timeout(const Duration(seconds: 2));
    revision++;
    expect((await catalog.getProduct(11)).maxPurchaseQuantity, 1);
    delayed.complete(page(11, 8));
    await old;
    final cart = CmsPreviewCartRepository(catalog);
    await expectLater(
      cart.addItem(productId: 11, quantity: 2),
      throwsA(_invalidQuantity),
    );
    expect((await cart.getCart()).items, isEmpty);
  });

  test('demo option uses its own parent price, stock and limit', () async {
    final catalog = CmsPreviewCatalogRepository(
      live: false,
      catalog: () async => {
        'products': [
          {'id': 1, 'name': 'Other', 'price_minor': '500'},
          {
            'id': 2,
            'name': 'Shirt',
            'type': 'variable',
            'price_minor': '1200',
            'add_to_cart': {'maximum': 2},
          },
          {'id': 3, 'type': 'variable', 'in_stock': false},
        ],
      },
    );
    final basket = CmsPreviewCartRepository(catalog);
    final option = (await catalog.getVariations(2)).single;
    expect(option.maxPurchaseQuantity, 2);
    final added = await basket.addItem(productId: option.id, quantity: 2);
    expect(added.totals.priceMinor, '2400');
    expect(added.items.single.name, 'Shirt');
    await expectLater(
      basket.addItem(productId: option.id),
      throwsA(_invalidQuantity),
    );
    final unavailable = (await catalog.getVariations(3)).single;
    expect(unavailable.isInStock, isFalse);
    await expectLater(
      basket.addItem(productId: unavailable.id),
      throwsA(_invalidQuantity),
    );
  });
}
