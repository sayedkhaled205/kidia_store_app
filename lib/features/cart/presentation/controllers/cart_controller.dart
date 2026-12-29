import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/core/live_updates/store_change_bus.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/core/commerce/store_offer.dart';
import 'package:mobishop_store_app/core/analytics/mobile_analytics.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_commerce.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_service.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/features/auth/presentation/providers/auth_providers.dart';
import '../../../auth/presentation/providers/odoo_customer_providers51.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_error.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_item.dart';
import 'package:mobishop_store_app/features/cart/domain/repositories/cart_repository.dart';
import 'package:mobishop_store_app/features/cart/presentation/adapters/product_purchase_selection.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_providers.dart';

class CartViewState {
  CartViewState({
    required this.cart,
    Set<String> pendingItemKeys = const <String>{},
    this.isCouponPending = false,
    this.isAddingItem = false,
    this.isRefreshing = false,
    this.lastErrorMessage,
  }) : pendingItemKeys = Set<String>.unmodifiable(pendingItemKeys);

  final Cart cart;
  final Set<String> pendingItemKeys;
  final bool isCouponPending;
  final bool isAddingItem;
  final bool isRefreshing;
  final String? lastErrorMessage;

  bool get hasPendingMutation =>
      pendingItemKeys.isNotEmpty || isCouponPending || isAddingItem;

  CartViewState copyWith({
    Cart? cart,
    Set<String>? pendingItemKeys,
    bool? isCouponPending,
    bool? isAddingItem,
    bool? isRefreshing,
    Object? lastErrorMessage = _notProvided,
  }) {
    return CartViewState(
      cart: cart ?? this.cart,
      pendingItemKeys: pendingItemKeys ?? this.pendingItemKeys,
      isCouponPending: isCouponPending ?? this.isCouponPending,
      isAddingItem: isAddingItem ?? this.isAddingItem,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      lastErrorMessage: identical(lastErrorMessage, _notProvided)
          ? this.lastErrorMessage
          : lastErrorMessage as String?,
    );
  }
}

const Object _notProvided = Object();

enum CouponClaimState { checking, queued, applying, applied, failed }

typedef _Claim = ({StoreOffer offer, CouponClaimState status});

class CartController extends AsyncNotifier<CartViewState> {
  // Only reads advertise this capability. A mutation can omit the launch
  // notices without re-enabling the previous cart dialog.
  bool _supportsLaunchOffers = false;
  bool get supportsLaunchOffers => _supportsLaunchOffers;

  int _mutationRevision = 0;
  bool _requiresExplicitRetry = false;
  Future<void>? _retryFuture;
  CartRepository get _repository => ref.read(cartRepositoryProvider);

  // Deliberately session-local. Never persist a customer's coupon or replay
  // a write after a transport error, sign-out, checkout or manual removal.
  final _claims = <String, _Claim>{};
  String? _claimOwner;
  String? _claimStore;
  bool get _sameOwner =>
      _claims.isNotEmpty &&
      ref.mounted &&
      _claimStore == AppConfig.apiBaseUrl &&
      _claimOwner == _authToken;
  bool _containsCoupon(Cart? cart, String code) =>
      cart?.coupons.any((coupon) => coupon.code.toLowerCase() == code) == true;
  CouponClaimState? claimState(String code) {
    final name = code.toLowerCase();
    if (_containsCoupon(state.asData?.value.cart, name)) {
      return CouponClaimState.applied;
    }
    return _sameOwner ? _claims[name]?.status : null;
  }

  Map<String, CouponClaimState> get outstandingClaims => _sameOwner
      ? {for (final c in _claims.values) c.offer.code: c.status}
      : const {};

  void _notifyClaim() {
    final current = state.asData?.value;
    if (current != null) state = AsyncData(current.copyWith());
  }

  void cancelClaim(String code) {
    if (_claims[code.toLowerCase()]?.status == CouponClaimState.applying) {
      return;
    }
    _claims.remove(code.toLowerCase());
    _notifyClaim();
  }

  Future<CouponClaimState> claimCoupon(StoreOffer offer) async {
    final key = offer.claim;
    if (AppConfig.commercePlatform != CommercePlatform.wooCommerce ||
        AppConfig.isCmsPreview ||
        key == null ||
        !offer.activeAt(DateTime.now())) {
      return CouponClaimState.failed;
    }
    final owner = _authToken;
    if (!_sameOwner) _claims.clear();
    _claimOwner = owner;
    _claimStore = AppConfig.apiBaseUrl;
    final previous = claimState(key.code);
    if (previous != null && previous != CouponClaimState.failed) {
      return previous;
    }
    _claims[key.code] = (offer: offer, status: CouponClaimState.checking);
    _notifyClaim();
    try {
      if (state.isLoading) await future;
      if (!_sameOwner) return CouponClaimState.failed;
      final current = state.asData?.value;
      if (current != null &&
          !current.hasPendingMutation &&
          !current.isRefreshing) {
        // A product/launch notice is only an invitation. Always consult a
        // current authenticated cart before sending a code to WooCommerce.
        await refreshCart();
      }
    } catch (_) {
      // A failed read never authorizes an apply.
    }
    if (!ref.mounted) return CouponClaimState.failed;
    if (owner != _authToken) return CouponClaimState.failed;
    if (_claims[key.code]?.status == CouponClaimState.checking) {
      _claims[key.code] = (offer: offer, status: CouponClaimState.failed);
      _notifyClaim();
    }
    return claimState(key.code) ?? CouponClaimState.failed;
  }

  Future<void> _checkClaims(Cart cart) async {
    if (!_sameOwner) return;
    for (final code in _claims.keys.toList()) {
      final claim = _claims[code]!;
      if (_containsCoupon(cart, code)) {
        _claims.remove(code);
        continue;
      }
      if (claim.status != CouponClaimState.queued &&
          claim.status != CouponClaimState.checking) {
        continue;
      }
      final offer = claim.offer;
      final eligibility = cart.claimable[offer.claim];
      final valid =
          offer.activeAt(DateTime.now()) &&
          !cart.automaticCodes.contains(code) &&
          cart.errors.isEmpty &&
          (eligibility == 'progress' || eligibility == 'eligible');
      if (!valid || cart.isEmpty || eligibility == 'progress') {
        _claims[code] = (
          offer: offer,
          status: valid ? CouponClaimState.queued : CouponClaimState.failed,
        );
        continue;
      }
      _claims[code] = (offer: offer, status: CouponClaimState.applying);
      await _mutateCoupon(() => _repository.applyCoupon(offer.code));
      if (!_sameOwner) return;
      final updated = state.asData?.value;
      if (_containsCoupon(updated?.cart, code)) {
        _claims.remove(code);
      } else {
        _claims[code] = (offer: offer, status: CouponClaimState.failed);
      }
      _notifyClaim();
      // Applying one code may change eligibility for other codes. Do not
      // submit any more from the now-stale snapshot.
      if (updated != null && updated.lastErrorMessage == null && _hasQueued) {
        await refreshCart();
      }
      return;
    }
    _notifyClaim();
  }

  bool get _hasQueued =>
      _sameOwner &&
      _claims.values.any((c) => c.status == CouponClaimState.queued);

  @override
  Future<CartViewState> build() async {
    _claims.clear();
    if (AppConfig.commercePlatform == CommercePlatform.odoo) {
      await ref.watch(odooCustomerSession51Provider.future);
      if (!ref.mounted) throw StateError('Shopping session ended.');
    }
    final String ownerToken = _authToken;
    final Cart cart = await ref.watch(cartRepositoryProvider).getCart();
    if (!ref.mounted || ownerToken != _authToken) {
      throw const CartRepositoryException(
        kind: CartFailureKind.unauthorized,
        message: 'The customer session changed.',
      );
    }
    _captureCart(cart);
    return CartViewState(cart: cart);
  }

  Future<void> retry() =>
      _retryFuture ??= _retry().whenComplete(() => _retryFuture = null);

  Future<void> _retry() async {
    if (!ref.mounted || (state.asData?.value.hasPendingMutation ?? false)) {
      return;
    }
    final String ownerToken = _authToken;
    state = const AsyncLoading<CartViewState>();
    final result = await AsyncValue.guard<CartViewState>(build);
    if (ref.mounted && ownerToken == _authToken) {
      if (result.hasValue) _requiresExplicitRetry = false;
      state = result;
    }
  }

  Future<void> refreshCart() async {
    final revision = _mutationRevision;
    final CartViewState? current = state.asData?.value;
    if (current == null) {
      await retry();
      return;
    }
    if (current.hasPendingMutation || current.isRefreshing) {
      return;
    }
    final String ownerToken = _authToken;

    state = AsyncData<CartViewState>(
      current.copyWith(isRefreshing: true, lastErrorMessage: null),
    );
    try {
      final Cart cart = await _repository.getCart();
      if (!ref.mounted ||
          ownerToken != _authToken ||
          revision != _mutationRevision) {
        return;
      }
      _captureCart(cart);
      state = AsyncData<CartViewState>(
        CartViewState(cart: cart, isRefreshing: false),
      );
      if (_sameOwner) await _checkClaims(cart);
    } catch (error) {
      if (!ref.mounted ||
          ownerToken != _authToken ||
          revision != _mutationRevision) {
        return;
      }
      final CartRepositoryException failure = _failure(error);
      state = AsyncData<CartViewState>(
        current.copyWith(
          cart: failure.serverCart ?? current.cart,
          isRefreshing: false,
          lastErrorMessage: failure.message,
        ),
      );
    }
  }

  Future<CartActionResult> updateQuantity(CartItem item, int quantity) async {
    if (!item.quantityLimits.accepts(quantity)) {
      return const CartActionResult.failure(
        'This quantity is not available for the selected product.',
      );
    }
    return _mutateItem(
      item.key,
      () => _repository.updateItem(key: item.key, quantity: quantity),
      eventName: quantity < item.quantity ? 'remove_from_cart' : 'add_to_cart',
      objectId: item.productId,
      label: item.name,
    );
  }

  Future<CartActionResult> removeItem(String key) {
    final CartItem? item = _itemForKey(key);
    return _mutateItem(
      key,
      () => _repository.removeItem(key),
      eventName: 'remove_from_cart',
      objectId: item?.productId ?? 0,
      label: item?.name ?? '',
    );
  }

  Future<CartActionResult> applyCoupon(String code) {
    _claims.remove(code.trim().toLowerCase());
    return _mutateCoupon(() => _repository.applyCoupon(code));
  }

  Future<CartActionResult> removeCoupon(String code) {
    _claims.remove(code.trim().toLowerCase());
    return _mutateCoupon(() => _repository.removeCoupon(code));
  }

  Future<CartActionResult> addSelection(ProductPurchaseSelection selection) {
    return _mutate(
      operation: () => _repository.addItem(
        productId: selection.productId,
        quantity: selection.quantity,
        variation: selection.variation,
      ),
      addingItem: true,
      eventName: 'add_to_cart',
      objectId: selection.productId,
    );
  }

  void clearActionError() {
    final CartViewState? current = state.asData?.value;
    if (current == null || current.lastErrorMessage == null) {
      return;
    }
    state = AsyncData<CartViewState>(current.copyWith(lastErrorMessage: null));
  }

  Future<CartActionResult> _mutateItem(
    String key,
    Future<Cart> Function() operation, {
    String eventName = 'cart_updated',
    int objectId = 0,
    String label = '',
  }) {
    return _mutate(
      operation: operation,
      itemKey: key,
      eventName: eventName,
      objectId: objectId,
      label: label,
    );
  }

  Future<CartActionResult> _mutateCoupon(Future<Cart> Function() operation) {
    return _mutate(operation: operation, couponPending: true);
  }

  Future<CartActionResult> _mutate({
    required Future<Cart> Function() operation,
    String? itemKey,
    bool couponPending = false,
    bool addingItem = false,
    String eventName = 'cart_updated',
    int objectId = 0,
    String label = '',
  }) async {
    final String requestedOwner = _authToken;
    final int requestedRevision = _mutationRevision;
    if (state.asData == null) {
      try {
        final error = state.error;
        if (!state.isLoading &&
            !_requiresExplicitRetry &&
            error is CartRepositoryException &&
            (error.kind == CartFailureKind.connection ||
                error.kind == CartFailureKind.timeout ||
                error.kind == CartFailureKind.server)) {
          // A new tap may recover a failed read, never an uncertain write.
          await retry();
        }
        if (!ref.mounted || requestedOwner != _authToken) {
          return const CartActionResult.failure(
            'The customer session changed.',
          );
        }
        await future;
      } catch (error) {
        return CartActionResult.failure(_failure(error).message);
      }
    }
    if (!ref.mounted || requestedOwner != _authToken) {
      return const CartActionResult.failure('The customer session changed.');
    }
    final CartViewState? current = state.asData?.value;
    if (current == null) {
      return const CartActionResult.failure(
        'Unable to load the cart. Please retry from your bag.',
      );
    }
    if (current.hasPendingMutation || requestedRevision != _mutationRevision) {
      return const CartActionResult.failure(
        'Please wait for the current cart update to finish.',
      );
    }
    final String ownerToken = _authToken;

    _mutationRevision++;
    state = AsyncData<CartViewState>(
      current.copyWith(
        pendingItemKeys: itemKey == null ? const <String>{} : <String>{itemKey},
        isCouponPending: couponPending,
        isAddingItem: addingItem,
        lastErrorMessage: null,
      ),
    );

    try {
      final Cart cart = await operation();
      if (!ref.mounted || ownerToken != _authToken) {
        return const CartActionResult.failure('The customer session changed.');
      }
      state = AsyncData<CartViewState>(CartViewState(cart: cart));
      if (eventName == 'add_to_cart') {
        ref
            .read(telemetryServiceProvider)
            .track(telemetryAdded(current.cart, cart));
      }
      final String token = _authToken;
      if (AppConfig.commercePlatform == CommercePlatform.wooCommerce) {
        ref
            .read(mobileAnalyticsProvider)
            .trackInBackground(
              eventName,
              objectId: objectId,
              label: label,
              authToken: token,
            );
      }
      _captureCart(cart);
      if (!couponPending && _hasQueued) await refreshCart();
      return const CartActionResult.success();
    } catch (error) {
      if (!ref.mounted || ownerToken != _authToken) {
        return const CartActionResult.failure('The customer session changed.');
      }
      final CartRepositoryException failure = _failure(error);
      Cart reconciledCart = failure.serverCart ?? current.cart;
      final code = failure.apiError?.code.toLowerCase() ?? '';
      final stockRejected = code.contains('stock');
      final quantityRejected =
          stockRejected ||
          code.contains('quantity_limit') ||
          code.endsWith('too_many_in_cart') ||
          code.endsWith('invalid_quantity') ||
          code.endsWith('readonly_quantity');
      final bool uncertain = switch (failure.kind) {
        CartFailureKind.timeout ||
        CartFailureKind.connection ||
        CartFailureKind.cancelled ||
        CartFailureKind.server ||
        CartFailureKind.invalidResponse ||
        CartFailureKind.unknown => true,
        _ => false,
      };
      if (stockRejected || (uncertain && failure.serverCart == null)) {
        // A lost acknowledgement may follow a successful write. Read the cart
        // before allowing another action; never replay the mutation.
        try {
          reconciledCart = await _repository.getCart();
        } catch (refreshError, stackTrace) {
          if (!ref.mounted || ownerToken != _authToken) {
            return const CartActionResult.failure(
              'The customer session changed.',
            );
          }
          if (uncertain) {
            _requiresExplicitRetry = true;
            const message =
                'Unable to confirm the cart update. Open your cart and refresh before trying again.';
            state = AsyncError<CartViewState>(
              CartRepositoryException(
                kind: CartFailureKind.unknown,
                message: message,
                cause: refreshError,
              ),
              stackTrace,
            );
            return const CartActionResult.failure(message);
          }
          // A stock rejection is definitive, so the prior cart remains usable.
        }
        if (!ref.mounted || ownerToken != _authToken) {
          return const CartActionResult.failure(
            'The customer session changed.',
          );
        }
      }
      if (stockRejected) {
        Future<void>(() {
          if (ref.mounted && ownerToken == _authToken) {
            ref.read(storeCatalogChangeBusProvider).notifyCatalogChanged();
          }
        });
      }
      final message = uncertain
          ? 'Check your refreshed cart before trying again; the previous update could not be confirmed.'
          : failure.message;
      if (uncertain) _captureCart(reconciledCart);
      state = AsyncData<CartViewState>(
        CartViewState(
          cart: reconciledCart,
          // A rejected add belongs to the product UI. Only the reconciled
          // cart can say whether an item already in the bag is unavailable.
          // Preserve warnings for writes whose outcome remains uncertain.
          lastErrorMessage: addingItem && !uncertain ? null : message,
        ),
      );
      return CartActionResult.failure(
        message,
        isStockError: quantityRejected && !uncertain,
      );
    }
  }

  CartRepositoryException _failure(Object error) {
    if (error is CartRepositoryException) {
      return error;
    }
    return CartRepositoryException(
      kind: CartFailureKind.unknown,
      message: 'The cart request failed unexpectedly.',
      cause: error,
    );
  }

  CartItem? _itemForKey(String key) {
    final CartViewState? current = state.asData?.value;
    if (current == null) return null;
    for (final CartItem item in current.cart.items) {
      if (item.key == key) return item;
    }
    return null;
  }

  String get _authToken {
    if (AppConfig.commercePlatform == CommercePlatform.odoo) {
      final client = ref.read(odooCustomerClient51Provider);
      return 'odoo:${client.sessionEpoch85}:${client.customer?.id ?? 0}';
    }
    if (AppConfig.commercePlatform == CommercePlatform.shopify) {
      // An opaque local owner generation, never the buyer secret or a Woo
      // session. Customer Account auth remains unsupported, not impersonated.
      final session = ref.read(shopifyBuyerCartSessionProvider);
      return 'shopify-guest:${session.generation}';
    }
    AppConfig.requireWooCommerceCustomerTransport('cart');
    final session = ref.read(authControllerProvider).value;
    return session == null || session.isExpired ? '' : session.token;
  }

  void _captureCart(Cart cart) {
    if (cart.launchOffers != null) _supportsLaunchOffers = true;
    if (AppConfig.commercePlatform != CommercePlatform.wooCommerce) return;
    ref
        .read(mobileAnalyticsProvider)
        .captureCartInBackground(cart, authToken: _authToken);
  }
}
