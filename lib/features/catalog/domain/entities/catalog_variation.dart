import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_attribute.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';

class CatalogVariation {
  const CatalogVariation({
    required this.id,
    required this.attributes,
    this.isPurchasable = true,
    this.isInStock = true,
    this.ean,
    this.soldIndividually = false,
    this.maxPurchaseQuantity,
    this.prices,
    this.image,
  });

  final int id;
  final List<CatalogVariationAttribute> attributes;
  final bool isPurchasable;
  final bool isInStock;
  final String? ean;
  final bool soldIndividually;
  final int? maxPurchaseQuantity;
  final CatalogMoney? prices;
  final CatalogImage? image;
}
