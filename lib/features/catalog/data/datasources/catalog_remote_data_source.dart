import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_filter_options.dart';
import 'store_api_filter_options.dart';
import 'package:mobishop_store_app/core/network/public_catalog_cache.dart';
import 'package:mobishop_store_app/core/network/store_api_client.dart';
import 'package:mobishop_store_app/core/network/store_api_exception.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_category_model.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_filter_data_model.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_json.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_product_model.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_variation_model.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_category_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';

abstract interface class CatalogRemoteDataSource {
  Future<CatalogPage<CatalogProductModel>> fetchProducts(
    CatalogProductQuery query,
  );

  Future<CatalogProductModel> fetchProduct(int productId);

  Future<List<CatalogVariationModel>> fetchVariations(int productId);

  Future<CatalogPage<CatalogCategoryModel>> fetchCategories(
    CatalogCategoryQuery query,
  );

  Future<CatalogFilterDataModel> fetchFilterData(
    CatalogProductQuery query, {
    Iterable<String> attributeTaxonomies = const <String>[],
  });
}

class StoreApiCatalogRemoteDataSource
    implements CatalogRemoteDataSource, CatalogFilterOptionsSource {
  const StoreApiCatalogRemoteDataSource(this._client);

  static const String _productsPath = '/wp-json/wc/store/v1/products';
  // Request whole images and pricing objects. Projecting individual nested
  // image fields can drop the gallery array on Store API installations.
  static const String _homeCardFields =
      'id,name,prices,images,is_in_stock,average_rating,review_count,brands,extensions';
  static const String _categoriesPath =
      '/wp-json/wc/store/v1/products/categories';
  static const String _categoryPagePath = '/wp-json/mobishop/v1/category-page';
  static const String _collectionDataPath =
      '/wp-json/wc/store/v1/products/collection-data';
  static const String _variationBridgePath = '/wp-json/mobishop/v1/products';

  final StoreApiClient _client;

  @override
  Future<CatalogFilterOptions> getFilterOptions({
    bool includeAttributes = true,
  }) => StoreApiFilterOptions(
    _client,
  ).getFilterOptions(includeAttributes: includeAttributes);

  // Use one server-side match for cards, all pages and filter counts.
  // The original query stays intact for older stores and SKU lookups.
  static final _arabicLetter = RegExp(
    r'[\u0621-\u063a\u0641-\u064a\u0671\u06a9\u06cc]',
  );

  static Map<String, dynamic> _productParameters(CatalogProductQuery query) {
    final parameters = query.toStoreApiQuery();
    if (_arabicLetter.hasMatch(query.search)) {
      parameters['mobishop_arabic_search'] = '1';
    }
    return parameters;
  }

  @override
  Future<CatalogPage<CatalogProductModel>> fetchProducts(
    CatalogProductQuery query,
  ) async {
    final parameters = _productParameters(query);
    if (query.homeCardsOnly) parameters['_fields'] = _homeCardFields;
    final StoreApiResponse response = await _client.get(
      _productsPath,
      queryParameters: parameters,
    );

    return _parsePage<CatalogProductModel>(
      response: response,
      requestedPage: query.page,
      requestedPerPage: query.perPage,
      parser: CatalogProductModel.fromJson,
      resourceName: 'products',
    );
  }

  @override
  Future<CatalogProductModel> fetchProduct(int productId) async {
    if (productId <= 0) {
      throw const FormatException('A product id must be positive.');
    }

    final StoreApiResponse response = await _client.get(
      '$_productsPath/$productId',
    );
    final Map<String, dynamic>? json = CatalogJson.object(response.data);
    if (json == null) {
      throw const FormatException(
        'The Store API product response must be an object.',
      );
    }
    return CatalogProductModel.fromJson(json);
  }

  @override
  Future<List<CatalogVariationModel>> fetchVariations(
    int productId, {
    bool previewOnly = false,
  }) async {
    if (productId <= 0) {
      throw const FormatException('A product id must be positive.');
    }

    // Only speculate on a transport that coalesces an overlapping tap and
    // rechecks invalidated responses. A snapshot can be an offline fallback.
    if (previewOnly && _client is! PublicCatalogCache) return const [];
    try {
      final StoreApiResponse bridgeResponse = await _client.get(
        '$_variationBridgePath/$productId/variations',
      );
      if (previewOnly &&
          (bridgeResponse.fromSnapshot ||
              (bridgeResponse.statusCode ?? 200) != 200)) {
        return const [];
      }
      if (bridgeResponse.data is! List) {
        throw const FormatException(
          'The variation bridge response must be an array.',
        );
      }
      final List<CatalogVariationModel> bridged = <CatalogVariationModel>[];
      for (final dynamic rawVariation in bridgeResponse.data as List<dynamic>) {
        final Map<String, dynamic>? variation = CatalogJson.object(
          rawVariation,
        );
        if (variation != null) {
          bridged.add(CatalogVariationModel.fromJson(variation));
        }
      }
      if (bridged.isNotEmpty) {
        return List<CatalogVariationModel>.unmodifiable(bridged);
      }
    } catch (_) {
      // Older plugin versions do not expose the exact variation matrix. Keep
      // the Store API fallback so catalog browsing remains backwards
      // compatible while the new bridge supplies authoritative stock data.
    }

    if (previewOnly) return const [];
    final CatalogProductModel parent = await fetchProduct(productId);
    if (parent.variations.isEmpty) {
      return const <CatalogVariationModel>[];
    }

    final Map<int, CatalogProductModel> details = <int, CatalogProductModel>{};
    final List<int> variationIds = parent.variations
        .map((variation) => variation.id)
        .toList(growable: false);

    for (int start = 0; start < variationIds.length; start += 100) {
      final int end = start + 100 < variationIds.length
          ? start + 100
          : variationIds.length;
      final List<int> batch = variationIds.sublist(start, end);
      final CatalogPage<CatalogProductModel> page = await fetchProducts(
        CatalogProductQuery(
          perPage: batch.length,
          includeIds: batch,
          parentIds: <int>[productId],
          productType: CatalogProductType.variation,
          sort: CatalogSort.includeOrder,
        ),
      );
      for (final CatalogProductModel detail in page.items) {
        details[detail.id] = detail;
      }
    }

    return List<CatalogVariationModel>.unmodifiable(
      parent.variations.map((variation) {
        final CatalogProductModel? detail = details[variation.id];
        return CatalogVariationModel(
          id: variation.id,
          attributes: variation.attributes,
          isPurchasable: detail?.isPurchasable ?? variation.isPurchasable,
          isInStock: detail?.isInStock ?? variation.isInStock,
          ean: detail?.ean ?? variation.ean,
          soldIndividually:
              (detail?.soldIndividually ?? false) || variation.soldIndividually,
          maxPurchaseQuantity:
              detail?.maxPurchaseQuantity ?? variation.maxPurchaseQuantity,
          prices: detail?.prices ?? variation.prices,
          image: detail?.primaryImage ?? variation.image,
        );
      }),
    );
  }

  @override
  Future<CatalogPage<CatalogCategoryModel>> fetchCategories(
    CatalogCategoryQuery query,
  ) async {
    StoreApiResponse response;
    final presentationQuery =
        query.parentId == null &&
        query.includeIds.isEmpty &&
        query.excludeIds.isEmpty &&
        query.search.isEmpty &&
        query.hideEmpty &&
        query.sort == CatalogCategorySort.menuOrder;
    if (!presentationQuery) {
      // category-page is an ordered CMS presentation, not a query endpoint:
      // it only reads page/per_page and would silently ignore roots/manual IDs.
      response = await _client.get(
        _categoriesPath,
        queryParameters: query.toStoreApiQuery(),
      );
    } else {
      try {
        response = await _client.get(
          _categoryPagePath,
          queryParameters: <String, dynamic>{
            'page': query.page,
            'per_page': query.perPage,
            '_mobile_cache_bust': DateTime.now().millisecondsSinceEpoch,
          },
        );
      } catch (_) {
        // Stores without the CMS category builder continue to use the standard
        // WooCommerce endpoint, so the same app build can move between staging
        // and live installations safely.
        response = await _client.get(
          _categoriesPath,
          queryParameters: query.toStoreApiQuery(),
        );
      }
    }

    return _parsePage<CatalogCategoryModel>(
      response: response,
      requestedPage: query.page,
      requestedPerPage: query.perPage,
      parser: CatalogCategoryModel.fromJson,
      resourceName: 'categories',
    );
  }

  @override
  Future<CatalogFilterDataModel> fetchFilterData(
    CatalogProductQuery query, {
    Iterable<String> attributeTaxonomies = const <String>[],
  }) async {
    final List<String> requestedTaxonomies = attributeTaxonomies
        .map((String taxonomy) => taxonomy.trim())
        .where((String taxonomy) => taxonomy.isNotEmpty)
        .toSet()
        .toList(growable: false);
    final Map<String, dynamic> parameters = _productParameters(query)
      ..remove('page')
      ..remove('per_page')
      ..remove('orderby')
      ..remove('order');
    // The same collection read covers every matching page, including brands
    // not yet represented in the grid. No additional directory query.
    if (parameters.isNotEmpty) {
      parameters['calculate_taxonomy_counts'] = 'product_brand';
      parameters.putIfAbsent('stock_status[]', () => const ['instock']);
    }
    parameters.addAll(const <String, dynamic>{
      'mobishop_available_sizes': true,
      'calculate_price_range': true,
      // The app uses price/attribute facets; these unused aggregates add work
      // to every filter read. Product/variation stock checks are separate.
      'calculate_rating_counts': false,
      'calculate_stock_status_counts': false,
    });
    for (int index = 0; index < requestedTaxonomies.length; index++) {
      parameters['calculate_attribute_counts[$index][taxonomy]'] =
          requestedTaxonomies[index];
      parameters['calculate_attribute_counts[$index][query_type]'] = 'or';
    }

    StoreApiResponse response;
    try {
      response = await _client.get(
        _collectionDataPath,
        queryParameters: parameters,
      );
    } on StoreApiException catch (error) {
      // Older WooCommerce versions may reject the optional brand taxonomy.
      if (error.statusCode != 400 ||
          !parameters.containsKey('calculate_taxonomy_counts')) {
        rethrow;
      }
      final legacy = Map<String, dynamic>.of(parameters)
        ..remove('calculate_taxonomy_counts');
      if (query.stock.isEmpty) legacy.remove('stock_status[]');
      response = await _client.get(
        _collectionDataPath,
        queryParameters: legacy,
      );
    }
    final Map<String, dynamic>? json = CatalogJson.object(response.data);
    if (json == null) {
      throw const FormatException(
        'The Store API collection response must be an object.',
      );
    }
    return CatalogFilterDataModel.fromJson(json);
  }

  CatalogPage<T> _parsePage<T>({
    required StoreApiResponse response,
    required int requestedPage,
    required int requestedPerPage,
    required T Function(Map<String, dynamic> json) parser,
    required String resourceName,
  }) {
    if (response.data is! List) {
      throw FormatException(
        'The Store API $resourceName response must be an array.',
      );
    }

    final List<T> items = <T>[];
    int discardedItems = 0;
    for (final dynamic rawItem in response.data as List<dynamic>) {
      final Map<String, dynamic>? item = CatalogJson.object(rawItem);
      if (item == null) {
        discardedItems++;
        continue;
      }

      try {
        items.add(parser(item));
      } on FormatException {
        discardedItems++;
      }
    }

    final int totalItems =
        _headerInt(response, 'x-wp-total') ?? items.length + discardedItems;
    final int fallbackPages = totalItems == 0
        ? 0
        : ((totalItems + requestedPerPage - 1) ~/ requestedPerPage);
    final int totalPages =
        _headerInt(response, 'x-wp-totalpages') ?? fallbackPages;

    return CatalogPage<T>(
      items: List<T>.unmodifiable(items),
      page: requestedPage,
      perPage: requestedPerPage,
      totalItems: totalItems < 0 ? 0 : totalItems,
      totalPages: totalPages < 0 ? 0 : totalPages,
      discardedItems: discardedItems,
      fromSnapshot: response.fromSnapshot,
    );
  }

  int? _headerInt(StoreApiResponse response, String name) {
    final int? value = int.tryParse(response.header(name) ?? '');
    return value == null || value < 0 ? null : value;
  }
}
