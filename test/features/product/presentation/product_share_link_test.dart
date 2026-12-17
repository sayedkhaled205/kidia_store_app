import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/core/push/app_page_link.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/product/presentation/product_share_link.dart';

void main() {
  const shop = 'https://shop.example/sub';
  const url = '$shop/product/دفاية-قطيفة-للأطفال/';
  Uri? share({
    String? source = url,
    int id = 123,
    int parent = 0,
    bool verified = false,
    String store = '$shop/',
    CommercePlatform platform = CommercePlatform.wooCommerce,
  }) => productShareLink(
    CatalogProduct(
      id: id,
      name: 'دفاية',
      slug: 'دفاية',
      type: 'variable',
      parentId: parent,
      permalink: source == null ? null : Uri.parse(source),
      prices: const CatalogMoney(
        currencyCode: 'EGP',
        currencyMinorUnit: 2,
        priceMinor: '200',
      ),
    ),
    platform: platform,
    storeUrl: store,
    appLinks: verified,
  );

  test('ordinary Woo stores use their own WordPress shortlink', () {
    expect(share().toString(), '$shop/?p=123');
    expect(share(store: shop).toString(), '$shop/?p=123');
  });

  test('verified app paths round trip without the escaped Arabic slug', () {
    final link = share(verified: true)!;
    expect(link.toString(), '$shop/app/product/123');
    expect(AppPageLink.productLocation(link, shop), '/product/123');
    expect(
      Uri.parse(
        'whatsapp://send?text=${Uri.encodeComponent('دفاية\n$link')}',
      ).queryParameters['text'],
      'دفاية\n$shop/app/product/123',
    );
  });

  test('keep original product targets, contextual URLs and shorter links', () {
    for (final source in [
      '$url?attribute_pa_color=pink',
      '$url#details',
      'https://shop.example/another/product/حذاء/',
      'https://shop.example/submarine/product/حذاء/',
      'https://other.example/product/حذاء/',
      '$shop/p/1',
      'https://shop.example:8443/sub/product/حذاء/',
    ]) {
      expect(share(source: source), Uri.parse(source));
    }
    for (final platform in [CommercePlatform.shopify, CommercePlatform.odoo]) {
      expect(share(platform: platform), Uri.parse(url));
    }
    expect(share(parent: 5), Uri.parse(url));
    expect(share(id: 0), Uri.parse(url));
    expect(share(store: ''), Uri.parse(url));
    expect(share(source: null), isNull);
  });
}
