import 'package:html/parser.dart' as html;
import 'package:mobishop_store_app/core/commerce/store_offer.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_attribute_model.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_category_model.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_image_model.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_json.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_money_model.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_variation_model.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_attribute.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_filter_options.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_variation.dart';

class CatalogProductModel extends CatalogProduct {
  const CatalogProductModel({
    required super.id,
    required super.name,
    required super.slug,
    required super.type,
    required super.prices,
    super.parentId,
    super.variationLabel,
    super.permalink,
    super.sku,
    super.ean,
    super.soldIndividually,
    super.maxPurchaseQuantity,
    super.summary,
    super.description,
    super.isFeatured,
    super.isOnSale,
    super.isPurchasable,
    super.isInStock,
    super.stockStatus,
    super.averageRating,
    super.reviewCount,
    super.images,
    super.categories,
    super.brands,
    super.tags,
    super.attributes,
    super.variations,
    super.sizeChart,
    super.offers,
    super.hasSizeGuideService,
  });

  factory CatalogProductModel.fromJson(Map<String, dynamic> json) {
    final int id = CatalogJson.integer(json['id']);
    if (id <= 0) {
      throw const FormatException('A catalog product must have a valid id.');
    }

    final bool isInStock = CatalogJson.boolean(json['is_in_stock']);
    final bool isOnBackorder = CatalogJson.boolean(json['is_on_backorder']);
    final double rawAverageRating = CatalogJson.decimal(json['average_rating']);
    final double averageRating = rawAverageRating < 0
        ? 0
        : rawAverageRating > 5
        ? 5
        : rawAverageRating;

    final gallery = <int, CatalogImage>{};
    final images = _parseImages(json['images'], gallery);
    return CatalogProductModel(
      id: id,
      name: _productName(
        CatalogJson.string(json['name'], fallback: 'Product $id'),
      ),
      slug: CatalogJson.string(json['slug'], fallback: id.toString()),
      type: CatalogJson.string(json['type'], fallback: 'simple'),
      parentId: CatalogJson.integer(json['parent']),
      variationLabel: CatalogJson.string(json['variation']),
      permalink: CatalogJson.webUri(json['permalink']),
      sku: CatalogJson.string(json['sku']),
      ean: _ean(json),
      soldIndividually: CatalogJson.boolean(json['sold_individually']),
      maxPurchaseQuantity: CatalogJson.storeApiPurchaseQuantityLimit(
        CatalogJson.object(json['add_to_cart'])?['maximum'],
      ),
      summary: CatalogJson.string(json['summary'] ?? json['short_description']),
      description: CatalogJson.string(json['description']),
      isFeatured: CatalogJson.boolean(json['is_featured']),
      isOnSale: CatalogJson.boolean(json['on_sale']),
      isPurchasable: CatalogJson.boolean(json['is_purchasable']),
      isInStock: isInStock,
      stockStatus: _parseStockStatus(
        json['stock_status'],
        isInStock: isInStock,
        isOnBackorder: isOnBackorder,
        hasAvailability: json.containsKey('is_in_stock'),
      ),
      averageRating: averageRating,
      reviewCount: _nonNegativeCount(json['review_count']),
      prices: CatalogMoneyModel.fromJson(json['prices']),
      images: images,
      categories: _parseCategories(json['categories']),
      brands: _parseBrands(json),
      tags: _parseTags(json['tags']),
      attributes: _parseAttributes(json['attributes'], gallery),
      variations: _parseVariations(json['variations']),
      sizeChart: parseSizeChart(json['extensions']),
      offers: StoreOffer.fromExtensions(json['extensions']),
      hasSizeGuideService:
          json['extensions'] is Map &&
          (json['extensions'] as Map).containsKey('kidia_size_chart'),
    );
  }

  // WooCommerce can return names such as G&#038;S. Decode references once
  // without interpreting the rest of a plain-text product name as markup.
  static final _reference = RegExp(
    r'&(?:#[0-9]{1,8}|#[xX][0-9a-fA-F]{1,8}|[a-zA-Z][a-zA-Z0-9]{1,31});',
  );

  static String _productName(String value) {
    if (!value.contains('&')) return value;
    return value.replaceAllMapped(_reference, (match) {
      final reference = match[0]!;
      return html.parseFragment(reference).text ?? reference;
    });
  }

  static final _centimeters = RegExp(
    r'^[0-9٠-٩۰-۹]+(?:[.,٫][0-9٠-٩۰-۹]+)?'
    r'(?:\s*[-–—]\s*[0-9٠-٩۰-۹]+(?:[.,٫][0-9٠-٩۰-۹]+)?)?$',
  );

  /// Preserve column indexes when partial rows are saved. A template alone
  /// must never create a chart or cause an otherwise usable product to fail.
  static CatalogSizeChart? parseSizeChart(Object? extensions) {
    if (extensions is! Map) return null;
    final chart = extensions['kidia_size_chart'];
    if (chart is! Map || chart['unit'] != 'cm') return null;
    final names = CatalogJson.list(chart['columns']);
    if (names.isEmpty || names.any((c) => c is! String || c.trim().isEmpty)) {
      return null;
    }
    final rows = <SizeChartRow>[];
    final used = <int>{};
    for (final raw in CatalogJson.list(chart['rows'])) {
      if (raw is! Map || raw['size'] is! String || raw['values'] is! List) {
        continue;
      }
      final size = (raw['size'] as String).trim();
      final values = CatalogJson.list(raw['values']);
      if (size.isEmpty || values.length > names.length) continue;
      final cells = List<String>.generate(names.length, (i) {
        final value = i < values.length ? values[i] : null;
        if (value is! String && value is! num) return '';
        final cell = value.toString().trim();
        if (!_centimeters.hasMatch(cell)) return '';
        used.add(i);
        return cell;
      });
      if (cells.any((cell) => cell.isNotEmpty)) {
        rows.add((size: size, values: cells));
      }
    }
    if (rows.isEmpty) return null;
    final indexes = used.toList()..sort();
    return CatalogSizeChart(
      columns: List.unmodifiable(
        indexes.map((i) => (names[i] as String).trim()),
      ),
      rows: List.unmodifiable(
        rows.map(
          (row) => (
            size: row.size,
            values: List<String>.unmodifiable(
              indexes.map((i) => row.values[i]),
            ),
          ),
        ),
      ),
    );
  }

  static String _ean(Map<String, dynamic> json) {
    final Map<String, dynamic>? extensions = CatalogJson.object(
      json['extensions'],
    );
    final Map<String, dynamic>? bridge = CatalogJson.object(
      extensions?['mobishop_cms'],
    );
    return CatalogJson.string(
      bridge?['global_unique_id'] ?? json['global_unique_id'],
    );
  }

  static List<CatalogCategory> _parseBrands(Map<String, dynamic> json) {
    final List<CatalogCategory> nativeBrands = _parseCategories(json['brands']);
    if (nativeBrands.isNotEmpty) {
      return nativeBrands;
    }
    final Map<String, dynamic>? extensions = CatalogJson.object(
      json['extensions'],
    );
    final Map<String, dynamic>? bridge = CatalogJson.object(
      extensions?['mobishop_cms'],
    );
    return _parseCategories(bridge?['brands']);
  }

  CatalogProduct toEntity() {
    return CatalogProduct(
      id: id,
      name: name,
      slug: slug,
      type: type,
      parentId: parentId,
      variationLabel: variationLabel,
      permalink: permalink,
      sku: sku,
      ean: ean,
      soldIndividually: soldIndividually,
      maxPurchaseQuantity: maxPurchaseQuantity,
      summary: summary,
      description: description,
      isFeatured: isFeatured,
      isOnSale: isOnSale,
      isPurchasable: isPurchasable,
      isInStock: isInStock,
      stockStatus: stockStatus,
      averageRating: averageRating,
      reviewCount: reviewCount,
      prices: prices,
      images: images,
      categories: categories,
      brands: brands,
      tags: tags,
      attributes: attributes,
      variations: variations,
      sizeChart: sizeChart,
      offers: offers,
      hasSizeGuideService: hasSizeGuideService,
    );
  }

  static List<CatalogImage> _parseImages(
    dynamic value,
    Map<int, CatalogImage> gallery,
  ) {
    final List<CatalogImage> result = <CatalogImage>[];
    for (final dynamic rawImage in CatalogJson.list(value)) {
      final CatalogImageModel? image = CatalogImageModel.tryParse(rawImage);
      if (image != null) {
        result.add(image);
        // Only match explicit IDs from this product, never gallery order.
        final id = rawImage is Map ? rawImage['id'] : null;
        if (id is int && id > 0) gallery[id] = image;
      }
    }
    return List<CatalogImage>.unmodifiable(result);
  }

  static List<CatalogCategory> _parseCategories(dynamic value) {
    final List<CatalogCategory> result = <CatalogCategory>[];
    for (final dynamic rawCategory in CatalogJson.list(value)) {
      final Map<String, dynamic>? category = CatalogJson.object(rawCategory);
      if (category == null) {
        continue;
      }
      try {
        result.add(CatalogCategoryModel.fromJson(category).toEntity());
      } on FormatException {
        continue;
      }
    }
    return List<CatalogCategory>.unmodifiable(result);
  }

  static List<CatalogTagOption> _parseTags(dynamic value) {
    final tags = <CatalogTagOption>[];
    final seenIds = <int>{};
    for (final dynamic rawTag in CatalogJson.list(value)) {
      final tag = CatalogJson.object(rawTag);
      if (tag == null || tag['name'] is! String) continue;
      final id = int.tryParse(CatalogJson.string(tag['id'])) ?? 0;
      final label = catalogFilterLabel(tag['name']);
      if (id > 0 && label.isNotEmpty && seenIds.add(id)) {
        tags.add(CatalogTagOption(id: id, label: label));
      }
    }
    return List<CatalogTagOption>.unmodifiable(tags);
  }

  static List<CatalogProductAttribute> _parseAttributes(
    dynamic value,
    Map<int, CatalogImage> gallery,
  ) {
    final List<CatalogProductAttribute> result = <CatalogProductAttribute>[];
    for (final dynamic rawAttribute in CatalogJson.list(value)) {
      final CatalogProductAttribute? attribute =
          CatalogAttributeModel.tryParseProduct(rawAttribute, gallery: gallery);
      if (attribute != null) {
        result.add(attribute);
      }
    }
    return List<CatalogProductAttribute>.unmodifiable(result);
  }

  static List<CatalogVariation> _parseVariations(dynamic value) {
    final List<CatalogVariation> result = <CatalogVariation>[];
    for (final dynamic rawVariation in CatalogJson.list(value)) {
      final Map<String, dynamic>? variation = CatalogJson.object(rawVariation);
      if (variation == null) {
        continue;
      }
      try {
        result.add(CatalogVariationModel.fromJson(variation).toEntity());
      } on FormatException {
        continue;
      }
    }
    return List<CatalogVariation>.unmodifiable(result);
  }

  static CatalogStockStatus _parseStockStatus(
    dynamic rawStatus, {
    required bool isInStock,
    required bool isOnBackorder,
    required bool hasAvailability,
  }) {
    switch (CatalogJson.string(rawStatus).toLowerCase()) {
      case 'instock':
      case 'in_stock':
        return CatalogStockStatus.inStock;
      case 'outofstock':
      case 'out_of_stock':
        return CatalogStockStatus.outOfStock;
      case 'onbackorder':
      case 'on_backorder':
        return CatalogStockStatus.onBackorder;
      default:
        if (isOnBackorder) {
          return CatalogStockStatus.onBackorder;
        }
        if (!hasAvailability) {
          return CatalogStockStatus.unknown;
        }
        return isInStock
            ? CatalogStockStatus.inStock
            : CatalogStockStatus.outOfStock;
    }
  }

  static int _nonNegativeCount(dynamic value) {
    final int parsed = CatalogJson.integer(value);
    if (parsed < 0) {
      return 0;
    }
    return parsed > 0x7fffffff ? 0x7fffffff : parsed;
  }
}
