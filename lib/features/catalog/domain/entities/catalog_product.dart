import 'package:mobishop_store_app/core/commerce/store_offer.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_attribute.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_filter_options.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_variation.dart';

enum CatalogStockStatus { inStock, outOfStock, onBackorder, unknown }

typedef SizeChartRow = ({String size, List<String> values});

/// A product's saved centimetre measurements, independent of stock and price.
class CatalogSizeChart {
  const CatalogSizeChart({required this.columns, required this.rows});

  final List<String> columns;
  final List<SizeChartRow> rows;
}

class CatalogProduct {
  const CatalogProduct({
    required this.id,
    required this.name,
    required this.slug,
    required this.type,
    required this.prices,
    this.parentId = 0,
    this.variationLabel = '',
    this.permalink,
    this.sku = '',
    this.ean = '',
    this.soldIndividually = false,
    this.maxPurchaseQuantity,
    this.summary = '',
    this.description = '',
    this.isFeatured = false,
    this.isOnSale = false,
    this.isPurchasable = false,
    this.isInStock = false,
    this.stockStatus = CatalogStockStatus.unknown,
    this.averageRating = 0,
    this.reviewCount = 0,
    this.images = const <CatalogImage>[],
    this.categories = const <CatalogCategory>[],
    this.brands = const <CatalogCategory>[],
    this.tags = const <CatalogTagOption>[],
    this.attributes = const <CatalogProductAttribute>[],
    this.variations = const <CatalogVariation>[],
    this.sizeChart,
    this.offers = const [],
    this.hasSizeGuideService = false,
  });

  final int id;
  final String name;
  final String slug;
  final String type;
  final int parentId;
  final String variationLabel;
  final Uri? permalink;
  final String sku;
  final String ean;
  final bool soldIndividually;
  final int? maxPurchaseQuantity;
  final String summary;
  final String description;
  final bool isFeatured;
  final bool isOnSale;
  final bool isPurchasable;
  final bool isInStock;
  final CatalogStockStatus stockStatus;
  final double averageRating;
  final int reviewCount;
  final CatalogMoney prices;
  final List<CatalogImage> images;
  final List<CatalogCategory> categories;

  /// Empty on older stores that do not expose WooCommerce product brands.
  final List<CatalogCategory> brands;

  /// WooCommerce product tags with term IDs usable by the catalog filter.
  final List<CatalogTagOption> tags;
  final List<CatalogProductAttribute> attributes;
  final List<CatalogVariation> variations;
  final CatalogSizeChart? sizeChart;
  final List<StoreOffer> offers;
  final bool hasSizeGuideService;

  CatalogImage? get primaryImage => images.isEmpty ? null : images.first;
  bool get hasVariations => variations.isNotEmpty || type == 'variable';
}
