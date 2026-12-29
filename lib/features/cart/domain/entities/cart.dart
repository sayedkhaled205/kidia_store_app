import 'package:mobishop_store_app/core/commerce/store_offer.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/rule_progress.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_address.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_coupon.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_error.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_item.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_totals.dart';

import 'cart_shipping.dart';

class Cart {
  Cart({
    required List<CartItem> items,
    required List<CartCoupon> coupons,
    this.offers = const [],
    this.ruleProgress = const [],
    this.launchOffers,
    this.claimable = const {},
    this.automaticCodes = const {},
    required this.totals,
    required this.shippingAddress,
    required this.billingAddress,
    required this.itemsCount,
    required this.itemsWeight,
    required this.needsPayment,
    required this.needsShipping,
    required this.hasCalculatedShipping,
    required List<String> paymentMethods,
    required List<CartError> errors,
    this.checkoutUrl,
    List<CartShippingPackage> shippingPackages = const [],
  }) : shippingPackages = List.unmodifiable(shippingPackages),
       items = List<CartItem>.unmodifiable(items),
       coupons = List<CartCoupon>.unmodifiable(coupons),
       paymentMethods = List<String>.unmodifiable(paymentMethods),
       errors = List<CartError>.unmodifiable(errors);

  final List<CartShippingPackage> shippingPackages;
  final List<CartItem> items;
  final List<CartCoupon> coupons;
  final List<StoreOffer> offers;
  final List<RuleProgress> ruleProgress;
  final List<StoreOffer>? launchOffers;
  final Map<ClaimKey, String> claimable;
  final Set<String> automaticCodes;
  final CartTotals totals;
  final CartAddress shippingAddress;
  final CartAddress billingAddress;
  final int itemsCount;
  final double itemsWeight;
  final bool needsPayment;
  final bool needsShipping;
  final bool hasCalculatedShipping;
  final List<String> paymentMethods;
  final List<CartError> errors;

  /// Verified platform-hosted checkout handoff, not an order/payment result.
  /// Contains buyer-session credentials. Never log or send to analytics.
  final Uri? checkoutUrl;

  bool get isEmpty => items.isEmpty;
}
