import 'dart:convert';
import '../../domain/entities/cart.dart';
import '../../domain/entities/cart_error.dart';
import '../../domain/entities/cart_item.dart';
import '../../domain/repositories/cart_repository.dart';
import '../models/cart_model.dart';
import '../../../catalog/domain/entities/catalog_product.dart';
import '../../../catalog/domain/repositories/catalog_repository.dart';

/// Isolated builder basket. Reads the preview catalog, never a customer cart.
/// Not registered in the native application entry point.
class CmsPreviewCartRepository implements CartRepository {
  CmsPreviewCartRepository(this.catalog);
  final CatalogRepository catalog;
  final Map<String, Map<String, dynamic>> _items = {};
  static const _previewQuantityLimit = 999;

  @override
  Future<Cart> getCart() async => _snapshot();

  @override
  Future<Cart> addItem({
    required int productId,
    int quantity = 1,
    List<CartItemVariation> variation = const [],
  }) async {
    _requirePositiveQuantity(quantity);
    final product = await catalog.getProduct(productId);
    final price = product.prices;
    final maximum = _purchaseLimit(product, productId);
    final options = variation.map((v) => v.toStoreApiJson()).toList()
      ..sort((a, b) => a['attribute']!.compareTo(b['attribute']!));
    final key = 'preview:$productId:${jsonEncode(options)}';
    final count = (_items[key]?['quantity'] as int? ?? 0) + quantity;
    _refreshMaximum(productId, maximum);
    _requireAvailableQuantity(count, _lineMaximum(productId, key, maximum));
    _items[key] = {
      'key': key,
      'id': productId,
      'quantity': count,
      'name': product.name,
      'sku': product.sku,
      'short_description': product.summary,
      'quantity_limits': {
        'minimum': 1,
        'maximum': maximum,
        'multiple_of': 1,
        'editable': true,
      },
      'images': product.images
          .map(
            (image) => {
              'src': image.source.toString(),
              'thumbnail': (image.thumbnail ?? image.source).toString(),
              'alt': image.alt,
            },
          )
          .toList(),
      'variation': options,
      'prices': {
        'price': price.priceMinor,
        'regular_price': price.regularPriceMinor,
        'sale_price': price.salePriceMinor,
        'currency_code': price.currencyCode,
        'currency_symbol': price.currencySymbol,
        'currency_minor_unit': price.currencyMinorUnit,
        'currency_prefix': price.currencyPrefix,
        'currency_suffix': price.currencySuffix,
      },
    };
    return _snapshot();
  }

  @override
  Future<Cart> updateItem({required String key, required int quantity}) async {
    _requirePositiveQuantity(quantity);
    final original = _items[key];
    if (original == null) throw _missingItem;
    final productId = original['id'] as int;
    final product = await catalog.getProduct(productId);
    if (!identical(_items[key], original)) {
      if (!_items.containsKey(key)) throw _missingItem;
      throw const CartRepositoryException(
        kind: CartFailureKind.conflict,
        message: 'This preview item changed. Please retry.',
      );
    }
    final maximum = _purchaseLimit(product, productId);
    _refreshMaximum(productId, maximum);
    _requireAvailableQuantity(quantity, _lineMaximum(productId, key, maximum));
    _items[key] = {...original, 'quantity': quantity};
    return _snapshot();
  }

  @override
  Future<Cart> removeItem(String key) async {
    _items.remove(key);
    return _snapshot();
  }

  @override
  Future<Cart> applyCoupon(
    String code,
  ) async => throw const CartRepositoryException(
    kind: CartFailureKind.configuration,
    message:
        'Coupon validation is available in the connected application, not the builder preview.',
  );

  @override
  Future<Cart> removeCoupon(String code) async => _snapshot();

  static const _missingItem = CartRepositoryException(
    kind: CartFailureKind.notFound,
    message: 'Preview item no longer exists.',
  );

  int _purchaseLimit(CatalogProduct product, int productId) {
    if (!product.isPurchasable || !product.isInStock) return 0;
    if (product.id == productId && product.hasVariations) return 0;
    if (product.soldIndividually) return 1;
    return product.maxPurchaseQuantity ?? _previewQuantityLimit;
  }

  void _refreshMaximum(int productId, int maximum) {
    for (final item in _items.values) {
      if (item['id'] == productId) {
        (item['quantity_limits'] as Map<String, dynamic>)['maximum'] = maximum;
      }
    }
  }

  int _lineMaximum(int productId, String key, int maximum) {
    // Distinct option labels can still describe the same variation ID.
    for (final item in _items.values) {
      if (item['id'] == productId && item['key'] != key) {
        maximum -= item['quantity'] as int;
      }
    }
    return maximum;
  }

  void _requirePositiveQuantity(int count) {
    if (count < 1) {
      throw const CartRepositoryException(
        kind: CartFailureKind.invalidInput,
        message: 'Choose a quantity of at least 1.',
      );
    }
  }

  void _requireAvailableQuantity(int count, int maximum) {
    if (count > maximum) {
      const error = CartError(
        code: 'preview_quantity_limit',
        message: 'This quantity is not available for the selected product.',
      );
      throw CartRepositoryException(
        kind: CartFailureKind.invalidInput,
        message: error.message,
        apiError: error,
        serverCart: _snapshot(),
      );
    }
  }

  Cart _snapshot() {
    var sum = BigInt.zero;
    var count = 0;
    final rows = <Map<String, dynamic>>[];
    for (final item in _items.values) {
      final price = item['prices'] as Map<String, dynamic>;
      final quantity = item['quantity'] as int;
      final total =
          (BigInt.tryParse('${price['price']}') ?? BigInt.zero) *
          BigInt.from(quantity);
      sum += total;
      count += quantity;
      final limits = item['quantity_limits'] as Map<String, dynamic>;
      final maximum = _lineMaximum(
        item['id'] as int,
        item['key'] as String,
        limits['maximum'] as int,
      );
      rows.add({
        ...item,
        'quantity_limits': {
          ...limits,
          'maximum': maximum,
          'editable': maximum > 0,
        },
        'totals': {...price, 'line_subtotal': '$total', 'line_total': '$total'},
      });
    }
    return CartModel.fromJson({
      'items': rows,
      'items_count': count,
      'totals': {
        ...?_items.values.firstOrNull?['prices'] as Map<String, dynamic>?,
        'total_items': '$sum',
        'total_price': '$sum',
      },
      'needs_payment': false,
      'needs_shipping': false,
    }).toEntity();
  }
}
