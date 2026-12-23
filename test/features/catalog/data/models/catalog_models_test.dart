import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_filter_data_model.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_category_model.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_money_model.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_product_model.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';

void main() {
  test('product names decode WooCommerce references once as plain text', () {
    String name(String text) =>
        CatalogProductModel.fromJson({'id': 42, 'name': text}).toEntity().name;
    expect(
      name('بنطلون جينز بيبي بناتي G&#038;S'),
      'بنطلون جينز بيبي بناتي G&S',
    );
    expect(name('G&#x26;S &amp; Kids&#039;'), "G&S & Kids'");
    expect(name('Kids & Baby <XL> &amp;lt;'), 'Kids & Baby <XL> &lt;');
    expect(name('G&S'), 'G&S');
    expect(name(' '), 'Product 42');
  });

  test(
    'brand counts retain only positive terms and distinguish unsupported from empty',
    () {
      Set<int>? ids(dynamic counts) => CatalogFilterDataModel.fromJson({
        'taxonomy_counts': counts,
      }).toEntity().availableBrandIds;
      expect(ids(null), isNull);
      expect(ids([]), isEmpty);
      expect(
        ids([
          {'term': '87', 'count': '1'},
          {'term': 87, 'count': 3},
          {'term': 12, 'count': 0},
          {'term': 1, 'count': -1},
          {'term': 'bad', 'count': 4},
          null,
        ]),
        {87},
      );
    },
  );
  test(
    'size facets distinguish legacy, authoritative empty and available terms',
    () {
      expect(
        CatalogFilterDataModel.fromJson({}).toEntity().availableSizes,
        isNull,
      );
      expect(
        CatalogFilterDataModel.fromJson({
          'available_sizes': [],
        }).toEntity().availableSizes,
        isEmpty,
      );
      final sizes = CatalogFilterDataModel.fromJson({
        'available_sizes': [
          {'taxonomy': 'pa_size', 'term': 's', 'label': 'Small'},
          {'taxonomy': 'invalid', 'term': 'x'},
        ],
      }).toEntity().availableSizes!;
      expect(sizes.single.term, 's');
      expect(sizes.single.label, 'Small');
    },
  );
  test(
    'category name highlight defaults off and survives saved presentation',
    () {
      final original = CatalogCategoryModel.fromJson({
        'id': 9,
        'name': 'Child',
      });
      expect(original.nameHighlightEnabled, isFalse);
      expect(original.nameVerticalPadding, 7);
      for (final value in [true, 1, '1', 'true']) {
        final settings = CatalogCategoryModel.fromJson({
          'id': 1,
          'presentation': {
            'name_highlight_enabled': value,
            'name_highlight_color': '#E0F2ED',
            'name_vertical_padding': '4',
          },
        }).toEntity();
        final child = original.withPresentation(settings);
        expect(child.nameHighlightEnabled, isTrue);
        expect(child.nameHighlightColor, '#E0F2ED');
        expect(child.nameVerticalPadding, 4);
        expect(child.id, 9);
        expect(child.name, 'Child');
      }
      for (final value in [false, 0, '0', 'false', null]) {
        final settings = CatalogCategoryModel.fromJson({
          'id': 1,
          'presentation': {
            'name_highlight_enabled': value,
            'name_highlight_color': 'invalid',
          },
        });
        expect(settings.nameHighlightEnabled, isFalse);
        expect(settings.nameHighlightColor, '#EFF8F5');
      }
    },
  );
  test('curated category layouts survive connector presentation parsing', () {
    for (final layout in [
      'top_tabs',
      'split_rows',
      'grouped_shelves',
      'text_directory',
    ]) {
      final category = CatalogCategoryModel.fromJson({
        'id': 41,
        'name': 'Department',
        'presentation': {
          'category_layout': layout,
          'navigation_mode': 'expand_inline',
        },
      });
      expect(category.categoryLayout, layout);
      expect(category.navigationMode, 'expand_inline');
    }
  });
  group('CatalogProductModel', () {
    test('distinguishes the Woo Store API placeholder from known limits', () {
      final product = CatalogProductModel.fromJson({
        'id': 42,
        'add_to_cart': {'maximum': '9999'},
        'variations': [
          {
            'id': 1,
            'add_to_cart': {'maximum': 9999},
          },
          {
            'id': 2,
            'add_to_cart': {'maximum': 4},
          },
          {'id': 3, 'max_purchase_quantity': 9999},
        ],
      }).toEntity();

      expect(product.maxPurchaseQuantity, isNull);
      expect(product.variations.map((item) => item.maxPurchaseQuantity), [
        null,
        4,
        9999,
      ]);
    });

    test('keeps public WooCommerce tag IDs and display labels', () {
      final product = CatalogProductModel.fromJson({
        'id': 42,
        'tags': [
          {'id': 243, 'name': 'بيجامة شتوي'},
          {'id': '244', 'name': 'Baby &amp; Kids'},
          {'id': 243, 'name': 'Duplicate'},
          {'id': 245, 'name': '&lt;i class=&quot;imported&quot;&gt;&lt;/i&gt;'},
          {'id': 246, 'name': ' '},
          {'id': 0, 'name': 'No term'},
          {'id': 6.5, 'name': 'Invalid term'},
          {'id': 247, 'name': true},
          'not an object',
        ],
      }).toEntity();

      expect(product.tags.map((tag) => tag.id), [243, 244]);
      expect(product.tags.map((tag) => tag.label), [
        'بيجامة شتوي',
        'Baby & Kids',
      ]);
      expect(CatalogProductModel.fromJson({'id': 42}).toEntity().tags, isEmpty);
    });

    test(
      'keeps exact barcodes and purchase limits on products and variants',
      () {
        final product = CatalogProductModel.fromJson({
          'id': 42,
          'sku': 'this-is-not-a-barcode',
          'global_unique_id': '1234567890123',
          'add_to_cart': {'maximum': '6'},
          'sold_individually': true,
          'extensions': {
            'mobishop_cms': {'global_unique_id': '0000123456789'},
          },
          'variations': [
            {
              'id': 1,
              'global_unique_id': '0012345678905',
              'max_purchase_quantity': 3,
            },
            {'id': 2, 'global_unique_id': '', 'sold_individually': 'yes'},
            {'id': 3, 'max_purchase_quantity': -1},
          ],
        }).toEntity();

        expect(product.ean, '0000123456789');
        expect(product.soldIndividually, isTrue);
        expect(product.maxPurchaseQuantity, 6);
        expect(product.variations[0].ean, '0012345678905');
        expect(product.variations[0].maxPurchaseQuantity, 3);
        expect(product.variations[1].ean, isEmpty);
        expect(product.variations[1].soldIndividually, isTrue);
        expect(product.variations[2].ean, isNull);
        expect(product.variations[2].maxPurchaseQuantity, isNull);

        final noBarcode = CatalogProductModel.fromJson({
          'id': 43,
          'sku': '01234',
          'global_unique_id': '1234567890123',
          'extensions': {
            'mobishop_cms': {'global_unique_id': ''},
          },
        });
        expect(noBarcode.ean, isEmpty);
        expect(
          CatalogProductModel.fromJson({'id': 44, 'sku': '01234'}).ean,
          isEmpty,
        );
      },
    );

    test(
      'parses a Store API product and tolerates malformed optional records',
      () {
        final CatalogProductModel product = CatalogProductModel.fromJson(
          <String, dynamic>{
            'id': 42,
            'name': 'Everyday Dress',
            'slug': 'everyday-dress',
            'type': 'variable',
            'permalink': 'https://shop.example.com/product/everyday-dress',
            'sku': 'DR-42',
            'short_description': '<p>Soft fabric</p>',
            'description': '<p>Full description</p>',
            'is_featured': 1,
            'on_sale': true,
            'is_purchasable': true,
            'is_in_stock': true,
            'average_rating': '4.75',
            'review_count': '12',
            'prices': <String, dynamic>{
              'currency_code': 'EGP',
              'currency_symbol': 'EGP',
              'currency_prefix': 'EGP ',
              'currency_minor_unit': 2,
              'price': '129950',
              'regular_price': '149950',
              'sale_price': '129950',
            },
            'images': <dynamic>[
              <String, dynamic>{
                'src': 'https://cdn.example.com/dress.jpg',
                'thumbnail': 'https://cdn.example.com/dress-300.jpg',
                'alt': 'Blue dress',
              },
              <String, dynamic>{'src': 'javascript:alert(1)'},
            ],
            'categories': <dynamic>[
              <String, dynamic>{'id': 3, 'name': 'Dresses', 'slug': 'dresses'},
              <String, dynamic>{'id': 0},
            ],
            'brands': <dynamic>[
              <String, dynamic>{
                'id': 7,
                'name': 'Sample Brand',
                'slug': 'sample-brand',
              },
            ],
            'attributes': <dynamic>[
              <String, dynamic>{
                'id': 1,
                'name': 'Size',
                'taxonomy': 'pa_size',
                'has_variations': true,
                'terms': <dynamic>[
                  <String, dynamic>{'id': 11, 'name': 'M', 'slug': 'm'},
                ],
              },
            ],
            'variations': <dynamic>[
              <String, dynamic>{
                'id': 99,
                'attributes': <dynamic>[
                  <String, dynamic>{'name': 'Size', 'value': 'M'},
                ],
              },
              <String, dynamic>{'id': 'broken'},
            ],
          },
        );

        expect(product.id, 42);
        expect(product.name, 'Everyday Dress');
        expect(product.stockStatus, CatalogStockStatus.inStock);
        expect(product.averageRating, 4.75);
        expect(product.prices.priceMinor, '129950');
        expect(product.prices.isDiscounted, isTrue);
        expect(
          product.prices.displayAmount(product.prices.priceMinor),
          'EGP 1299.50',
        );
        expect(product.images, hasLength(1));
        expect(product.categories.single.name, 'Dresses');
        expect(product.brands.single.slug, 'sample-brand');
        expect(product.attributes.single.terms.single.slug, 'm');
        expect(product.variations.single.id, 99);
      },
    );

    test('requires only a valid product id and supplies safe fallbacks', () {
      final CatalogProductModel product = CatalogProductModel.fromJson(
        <String, dynamic>{'id': '5'},
      );

      expect(product.name, 'Product 5');
      expect(product.slug, '5');
      expect(product.type, 'simple');
      expect(product.prices.hasPrice, isFalse);
    });

    test('reads third-party brands from the CMS Store API extension', () {
      final CatalogProductModel product = CatalogProductModel.fromJson(
        <String, dynamic>{
          'id': 19,
          'name': 'Branded product',
          'slug': 'branded-product',
          'type': 'simple',
          'prices': <String, dynamic>{'price': '100'},
          'brands': <dynamic>[],
          'extensions': <String, dynamic>{
            'mobishop_cms': <String, dynamic>{
              'brands': <dynamic>[
                <String, dynamic>{'id': 7, 'name': 'Shose', 'slug': 'shose'},
              ],
            },
          },
        },
      );

      expect(product.brands.single.name, 'Shose');
    });

    test('rejects an unusable product record', () {
      expect(
        () => CatalogProductModel.fromJson(<String, dynamic>{'id': 0}),
        throwsFormatException,
      );
    });
  });

  test('category parser ignores unsafe image URLs and normalizes counts', () {
    final CatalogCategoryModel category = CatalogCategoryModel.fromJson(
      <String, dynamic>{
        'id': 8,
        'name': 'Shoes',
        'slug': 'shoes',
        'count': -4,
        'image': <String, dynamic>{'src': 'file:///private/image.png'},
        'presentation': <String, dynamic>{
          'category_layout': 'sidebar',
          'grid_columns': 4,
          'card_radius': 22,
          'card_gap': 13,
          'card_width_percent': 76,
          'card_height': 144,
          'margin_top': 7,
          'margin_bottom': 8,
          'space_up': 9,
          'space_down': 10,
          'element_background_color': '#FDF4E7',
          'show_arrow': false,
          'image_size': 104,
          'image_shape': 'circle',
          'image_radius': 32,
          'image_fit': 'cover',
          'image_effect': 'shadow',
          'image_scale': 125,
          'image_position': 'top',
          'border_width': 3,
          'border_color': '#112233',
          'background_color': '#F5F5F5',
          'image_text_gap': 18,
          'font_size': 19,
          'font_color': '#445566',
          'font_weight': 600,
          'text_align': 'center',
          'text_max_lines': 3,
          'line_height': 145,
        },
      },
    );

    expect(category.count, 0);
    expect(category.image, isNull);
    expect(category.imageSize, 104);
    expect(category.categoryLayout, 'sidebar');
    expect(category.gridColumns, 4);
    expect(category.cardRadius, 22);
    expect(category.cardGap, 13);
    expect(category.cardWidthPercent, 76);
    expect(category.cardHeight, 144);
    expect(category.marginTop, 7);
    expect(category.marginBottom, 8);
    expect(category.spaceUp, 9);
    expect(category.spaceDown, 10);
    expect(category.elementBackgroundColor, '#FDF4E7');
    expect(category.showArrow, isFalse);
    expect(category.imageShape, 'circle');
    expect(category.imageRadius, 0.32);
    expect(category.imageFit, 'cover');
    expect(category.imageEffect, 'shadow');
    expect(category.imageScale, 1.25);
    expect(category.imagePosition, 'top');
    expect(category.imageBorderWidth, 3);
    expect(category.imageBorderColor, '#112233');
    expect(category.imageBackgroundColor, '#F5F5F5');
    expect(category.imageTextGap, 18);
    expect(category.fontSize, 19);
    expect(category.fontColor, '#445566');
    expect(category.fontWeight, 600);
    expect(category.textAlign, 'center');
    expect(category.textMaxLines, 3);
    expect(category.lineHeight, 1.45);
  });

  test(
    'money preserves very large minor-unit amounts without precision loss',
    () {
      final CatalogMoneyModel money =
          CatalogMoneyModel.fromJson(<String, dynamic>{
            'currency_code': 'USD',
            'currency_symbol': r'$',
            'currency_minor_unit': 2,
            'price': '999999999999999999999999',
          });

      expect(
        money.decimalAmount(money.priceMinor),
        '9999999999999999999999.99',
      );
      expect(
        money.displayAmount(money.priceMinor),
        r'$9999999999999999999999.99',
      );
    },
  );
}
