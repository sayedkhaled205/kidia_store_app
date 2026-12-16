import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/push/app_page_link.dart';
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';

class CaptureRepository implements CatalogRepository {
  CatalogProductQuery? last;
  @override
  Future<CatalogPage<CatalogProduct>> getProducts(
    CatalogProductQuery query,
  ) async {
    last = query;
    return CatalogPage(
      items: const [],
      page: 1,
      perPage: 20,
      totalItems: 0,
      totalPages: 0,
    );
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test('product shares map to one product on this exact store only', () {
    const store = 'https://shop.example/kids/';
    const shared = 'https://shop.example/kids/app/product/656217';
    for (final link in [
      shared,
      '$shared/',
      '$shared?utm_source=wa#promo',
      '$shared?mobishop_page=%2Fcheckout',
    ]) {
      expect(
        AppPageLink.productLocation(Uri.parse(link), store),
        '/product/656217',
      );
      expect(AppPageLink.fromStoreUrl(link, store), '/product/656217');
    }
    for (final link in [
      'http://shop.example/kids/app/product/42',
      'https://other.example/kids/app/product/42',
      'https://shop.example:8443/kids/app/product/42',
      'https://name@shop.example/kids/app/product/42',
      'https://shop.example/app/product/42',
      'https://shop.example/kids/app/product/0',
      'https://shop.example/kids/app/product/01',
      'https://shop.example/kids/app/product/-1',
      'https://shop.example/kids/app/product/9999999999999999999',
      'https://shop.example/kids/app/product/42/checkout',
      'https://shop.example/kids/app/product/42%2Fcheckout',
      'https://shop.example/kids/product/42',
      '/kids/app/product/42',
    ]) {
      expect(
        AppPageLink.productLocation(Uri.parse(link), store),
        isNull,
        reason: link,
      );
      expect(AppPageLink.fromStoreUrl(link, store), isNull, reason: link);
    }
    const old = 'https://shop.example/kids/?mobishop_page=%2Fproduct%2F42';
    expect(AppPageLink.fromStoreUrl(old, store), '/product/42');
    expect(AppPageLink.productLocation(Uri.parse(old), store), isNull);
  });
  test('links open only safe destinations in their own store', () {
    Uri link(String route) =>
        Uri.https('shop.example', '/shop/', {'mobishop_page': route});
    expect(
      AppPageLink.location(
        link('/categories/42?name=ملابس'),
        'https://shop.example/shop',
      ),
      '/categories/42?name=ملابس',
    );
    expect(
      AppPageLink.location(link('/products'), 'https://other.example/shop'),
      isNull,
    );
    for (final route in [
      '//evil.test',
      'https://evil.test',
      '/orders/123',
      '/account?token=secret',
      '/product/0',
      '/products#token',
    ]) {
      expect(
        AppPageLink.location(link(route), 'https://shop.example/shop'),
        isNull,
      );
    }
  });
  test('filtered category round-trips into the same server query', () async {
    final repo = CaptureRepository();
    final original = CatalogProductListController(
      repo,
      request: const CatalogProductListRequest(
        title: 'سالوبت',
        search: 'قطن',
        categoryId: 42,
        initialSort: CatalogSort.priceLowToHigh,
        initialFilters: CatalogProductFilters(
          onSaleOnly: true,
          minimumPriceMinor: '10000',
          maximumPriceMinor: '50000',
          brandId: 7,
          tags: [CatalogTagOption(id: 9, label: 'صيف')],
          sizes: [
            CatalogSizeOption(
              taxonomy: 'pa_size',
              term: '2-3',
              label: '٢-٣ سنوات',
            ),
          ],
          colors: [
            CatalogSizeOption(
              taxonomy: 'pa_color',
              term: 'blue',
              label: 'أزرق',
            ),
          ],
        ),
      ),
    );
    await original.loadInitial();
    final query = repo.last!.toStoreApiQuery();
    final encoded = CatalogPageState.encode(original);
    final restored = CatalogPageState.restore(
      encoded,
      const CatalogProductListRequest(),
    );
    final reopened = CatalogProductListController(repo, request: restored);
    await reopened.loadInitial();
    expect(repo.last!.toStoreApiQuery(), query);
    expect(reopened.state.filters.sizes.single.label, '٢-٣ سنوات');
    expect(encoded.contains('token'), isFalse);
    original.dispose();
    reopened.dispose();
  });
  test('malformed catalog state leaves ordinary navigation intact', () {
    const request = CatalogProductListRequest(categoryId: 5);
    for (final value in ['bad!', 'e30', 'x' * 2000]) {
      expect(CatalogPageState.restore(value, request), same(request));
    }
  });
}
