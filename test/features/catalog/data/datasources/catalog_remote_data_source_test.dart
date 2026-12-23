import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/network/store_api_client.dart';
import 'package:mobishop_store_app/core/network/store_api_exception.dart';
import 'package:mobishop_store_app/features/catalog/data/datasources/catalog_remote_data_source.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_category_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';

void main() {
  test(
    'Arabic search uses the same scoped option on cards, pages and facets',
    () async {
      for (final term in ['دفا', 'دفايه', 'أطفال', 'طقم Lovely bear', 'بيبى']) {
        final client = _FakeStoreApiClient(
          response: const StoreApiResponse(data: []),
        );
        final source = StoreApiCatalogRemoteDataSource(client);
        for (final home in [true, false]) {
          final query = CatalogProductQuery(
            search: term,
            homeCardsOnly: home,
            page: 2,
          );
          await source.fetchProducts(query);
          expect(client.lastQuery?['search'], term);
          expect(client.lastQuery?['mobishop_arabic_search'], '1');
          expect(client.lastQuery?['page'], 2);
        }
        final filters = _FakeStoreApiClient(
          response: const StoreApiResponse(data: <String, dynamic>{}),
        );
        await StoreApiCatalogRemoteDataSource(
          filters,
        ).fetchFilterData(CatalogProductQuery(search: term));
        expect(filters.lastQuery?['mobishop_arabic_search'], '1');
        expect(filters.lastQuery?['search'], term);
      }
      for (final term in ['', 'lovely bear', '1234']) {
        final client = _FakeStoreApiClient(
          response: const StoreApiResponse(data: []),
        );
        await StoreApiCatalogRemoteDataSource(
          client,
        ).fetchProducts(CatalogProductQuery(search: term));
        expect(client.lastQuery, isNot(contains('mobishop_arabic_search')));
      }
    },
  );

  test(
    'selector83 explicit roots and manual IDs bypass the query-blind CMS endpoint',
    () async {
      final client = _FakeStoreApiClient(
        response: const StoreApiResponse(data: []),
      );
      final source = StoreApiCatalogRemoteDataSource(client);
      await source.fetchCategories(
        CatalogCategoryQuery(
          parentId: 0,
          hideEmpty: false,
          sort: CatalogCategorySort.name,
        ),
      );
      expect(client.lastPath, '/wp-json/wc/store/v1/products/categories');
      expect(client.lastQuery!['parent'], 0);
      expect(client.lastQuery!['hide_empty'], false);
      await source.fetchCategories(
        CatalogCategoryQuery(
          includeIds: [9, 8],
          perPage: 2,
          hideEmpty: false,
          sort: CatalogCategorySort.include,
        ),
      );
      expect(client.lastPath, '/wp-json/wc/store/v1/products/categories');
      expect(client.lastQuery!['include'], '9,8');
      expect(client.lastQuery!['orderby'], 'include');
    },
  );
  group('StoreApiCatalogRemoteDataSource', () {
    test(
      'parses product pagination headers and discards only invalid records',
      () async {
        final _FakeStoreApiClient client = _FakeStoreApiClient(
          response: const StoreApiResponse(
            data: <dynamic>[
              <String, dynamic>{
                'id': 1,
                'name': 'Valid product',
                'prices': <String, dynamic>{'price': '1000'},
              },
              <String, dynamic>{'id': 0},
              'not-an-object',
            ],
            headers: <String, List<String>>{
              'x-wp-total': <String>['23'],
              'x-wp-totalpages': <String>['3'],
            },
          ),
        );
        final StoreApiCatalogRemoteDataSource source =
            StoreApiCatalogRemoteDataSource(client);

        final page = await source.fetchProducts(
          CatalogProductQuery(page: 2, perPage: 10),
        );

        expect(page.items.single.id, 1);
        expect(page.page, 2);
        expect(page.perPage, 10);
        expect(page.totalItems, 23);
        expect(page.totalPages, 3);
        expect(page.discardedItems, 2);
        expect(page.hasNextPage, isTrue);
        expect(client.lastPath, '/wp-json/wc/store/v1/products');
        expect(client.lastQuery?['page'], 2);
        expect(client.lastQuery, isNot(contains('_fields')));
      },
    );

    test(
      'Home pages project only card fields without losing prices or images',
      () async {
        final client = _FakeStoreApiClient(
          response: const StoreApiResponse(
            data: [
              {
                'id': 34,
                'name': 'Sale card',
                'prices': {
                  'price': '16600',
                  'regular_price': '19500',
                  'currency_code': 'EGP',
                  'currency_minor_unit': 2,
                },
                'is_in_stock': true,
                'images': [
                  {'src': 'https://example.com/item-1.jpg'},
                  {'src': 'https://example.com/item-2.jpg'},
                ],
                'extensions': {
                  'mobishop_cms': {
                    'brands': [
                      {'id': 37, 'name': 'Kidia', 'slug': 'kidia'},
                    ],
                  },
                },
              },
            ],
            headers: {
              'x-wp-total': ['30'],
              'x-wp-totalpages': ['3'],
            },
          ),
        );
        final source = StoreApiCatalogRemoteDataSource(client);
        for (final page in [1, 2]) {
          final result = await source.fetchProducts(
            CatalogProductQuery(
              homeCardsOnly: true,
              page: page,
              perPage: 12,
              onSale: true,
              brandIds: [37],
              sort: CatalogSort.newest,
            ),
          );
          expect(client.lastQuery, {
            'page': page,
            'per_page': 12,
            'on_sale': true,
            'brand': '37',
            'orderby': 'date',
            'order': 'desc',
            '_fields':
                'id,name,prices,images,is_in_stock,average_rating,review_count,brands,extensions',
          });
          final product = result.items.single;
          expect(result.hasNextPage, isTrue);
          expect(product.prices.priceMinor, '16600');
          expect(product.prices.regularPriceMinor, '19500');
          expect(product.images, hasLength(2));
          expect(product.brands.single.id, 37);
          expect(product.isInStock, isTrue);
        }
      },
    );

    test('parses categories from the CMS category page builder', () async {
      final _FakeStoreApiClient client = _FakeStoreApiClient(
        response: const StoreApiResponse(
          data: <dynamic>[
            <String, dynamic>{
              'id': 4,
              'name': 'Accessories',
              'slug': 'accessories',
            },
          ],
        ),
      );
      final StoreApiCatalogRemoteDataSource source =
          StoreApiCatalogRemoteDataSource(client);

      final page = await source.fetchCategories(CatalogCategoryQuery());

      expect(page.items.single.slug, 'accessories');
      expect(client.lastPath, '/wp-json/mobishop/v1/category-page');
      expect(client.lastQuery?['per_page'], 100);
    });

    test('falls back to WooCommerce categories without the plugin', () async {
      final _FallbackCategoryClient client = _FallbackCategoryClient();
      final StoreApiCatalogRemoteDataSource source =
          StoreApiCatalogRemoteDataSource(client);

      final page = await source.fetchCategories(CatalogCategoryQuery());

      expect(page.items.single.id, 8);
      expect(client.paths, <String>[
        '/wp-json/mobishop/v1/category-page',
        '/wp-json/wc/store/v1/products/categories',
      ]);
    });

    test(
      'requests collection filter data without pagination parameters',
      () async {
        final _FakeStoreApiClient client = _FakeStoreApiClient(
          response: const StoreApiResponse(
            data: <String, dynamic>{
              'price_range': <String, dynamic>{
                'min_price': '500',
                'max_price': '9000',
              },
              'rating_counts': <dynamic>[
                <String, dynamic>{'rating': 5, 'count': 12},
              ],
            },
          ),
        );
        final StoreApiCatalogRemoteDataSource source =
            StoreApiCatalogRemoteDataSource(client);

        final filters = await source.fetchFilterData(
          CatalogProductQuery(page: 3, perPage: 5, categoryIds: <int>[2]),
          attributeTaxonomies: <String>['pa_size', 'pa_color'],
        );

        expect(filters.minimumPriceMinor, '500');
        expect(filters.maximumPriceMinor, '9000');
        expect(filters.ratingCounts.single.count, 12);
        expect(client.lastQuery?.containsKey('page'), isFalse);
        expect(client.lastQuery?.containsKey('per_page'), isFalse);
        expect(client.lastQuery?['category'], '2');
        expect(client.lastQuery?['calculate_price_range'], isTrue);
        expect(client.lastQuery?['mobishop_available_sizes'], isTrue);
        expect(client.lastQuery?['calculate_taxonomy_counts'], 'product_brand');
        expect(client.lastQuery?['stock_status[]'], ['instock']);
        expect(client.lastQuery?['calculate_rating_counts'], isFalse);
        expect(client.lastQuery?['calculate_stock_status_counts'], isFalse);
        expect(
          client.lastQuery?['calculate_attribute_counts[0][taxonomy]'],
          'pa_size',
        );
        expect(
          client.lastQuery?['calculate_attribute_counts[1][taxonomy]'],
          'pa_color',
        );
      },
    );

    test(
      'brand counts follow tag scope and skip an unrestricted request',
      () async {
        final client = _FakeStoreApiClient(
          response: const StoreApiResponse(
            data: {
              'taxonomy_counts': [
                {'term': 297, 'count': 6},
                {'term': 6, 'count': 0},
              ],
            },
          ),
        );
        final source = StoreApiCatalogRemoteDataSource(client);
        final result = await source.fetchFilterData(
          CatalogProductQuery(tagIds: [1107]),
        );
        expect(client.lastQuery?['tag'], '1107');
        expect(client.lastQuery?['calculate_taxonomy_counts'], 'product_brand');
        expect(result.toEntity().availableBrandIds, {297});
        await source.fetchFilterData(CatalogProductQuery());
        expect(
          client.lastQuery?.containsKey('calculate_taxonomy_counts'),
          isFalse,
        );
        expect(client.lastQuery?.containsKey('stock_status[]'), isFalse);
      },
    );

    test(
      'unsupported brand facets preserve size metadata without retrying outages',
      () async {
        final legacy = _LegacyBrandClient(400);
        final query = CatalogProductQuery(categoryIds: [44]);
        final result = await StoreApiCatalogRemoteDataSource(
          legacy,
        ).fetchFilterData(query);
        expect(result.availableSizes, isEmpty);
        expect(result.availableBrandIds, isNull);
        expect(legacy.queries, hasLength(2));
        expect(
          legacy.queries.first['calculate_taxonomy_counts'],
          'product_brand',
        );
        expect(
          legacy.queries.last.containsKey('calculate_taxonomy_counts'),
          isFalse,
        );
        expect(legacy.queries.last['category'], '44');
        expect(legacy.queries.last['mobishop_available_sizes'], isTrue);
        final failure = _LegacyBrandClient(502);
        await expectLater(
          StoreApiCatalogRemoteDataSource(failure).fetchFilterData(query),
          throwsA(isA<StoreApiException>()),
        );
        expect(failure.queries, hasLength(1));
      },
    );

    test(
      'hydrates exact purchasable variation data from the mobile bridge',
      () async {
        final _QueueStoreApiClient client = _QueueStoreApiClient(
          <StoreApiResponse>[
            const StoreApiResponse(
              data: <dynamic>[
                <String, dynamic>{
                  'id': 501,
                  'attributes': <dynamic>[
                    <String, dynamic>{
                      'name': 'Size',
                      'taxonomy': 'pa_size',
                      'value': 'm',
                    },
                  ],
                  'is_purchasable': true,
                  'is_in_stock': false,
                  'prices': <String, dynamic>{
                    'currency_code': 'USD',
                    'currency_minor_unit': 2,
                    'price': '1250',
                  },
                },
              ],
            ),
          ],
        );
        final StoreApiCatalogRemoteDataSource source =
            StoreApiCatalogRemoteDataSource(client);

        final variations = await source.fetchVariations(50);

        expect(variations.single.id, 501);
        expect(variations.single.attributes.single.value, 'm');
        expect(variations.single.prices?.priceMinor, '1250');
        expect(variations.single.isPurchasable, isTrue);
        expect(variations.single.isInStock, isFalse);
        expect(
          client.paths.single,
          '/wp-json/mobishop/v1/products/50/variations',
        );
      },
    );
  });
}

class _FakeStoreApiClient implements StoreApiClient {
  _FakeStoreApiClient({required this.response});

  final StoreApiResponse response;
  String? lastPath;
  Map<String, dynamic>? lastQuery;

  @override
  Future<StoreApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    lastPath = path;
    lastQuery = queryParameters == null
        ? null
        : Map<String, dynamic>.from(queryParameters);
    return response;
  }
}

class _QueueStoreApiClient implements StoreApiClient {
  _QueueStoreApiClient(this._responses);

  final List<StoreApiResponse> _responses;
  final List<Map<String, dynamic>> queries = <Map<String, dynamic>>[];
  final List<String> paths = <String>[];
  int _index = 0;

  @override
  Future<StoreApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    paths.add(path);
    queries.add(Map<String, dynamic>.from(queryParameters ?? const {}));
    if (_index >= _responses.length) {
      throw StateError('No fake Store API response is available.');
    }
    return _responses[_index++];
  }
}

class _FallbackCategoryClient implements StoreApiClient {
  final List<String> paths = <String>[];

  @override
  Future<StoreApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    paths.add(path);
    if (path == '/wp-json/mobishop/v1/category-page') {
      throw StateError('Plugin endpoint is unavailable.');
    }
    return const StoreApiResponse(
      data: <dynamic>[
        <String, dynamic>{'id': 8, 'name': 'Fallback', 'slug': 'fallback'},
      ],
    );
  }
}

class _LegacyBrandClient implements StoreApiClient {
  _LegacyBrandClient(this.status);
  final int status;
  final queries = <Map<String, dynamic>>[];

  @override
  Future<StoreApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    queries.add(queryParameters!);
    if (queries.length == 1) {
      throw StoreApiException(
        kind: StoreApiFailureKind.server,
        message: 'Fixture',
        statusCode: status,
      );
    }
    return const StoreApiResponse(data: {'available_sizes': []});
  }
}
