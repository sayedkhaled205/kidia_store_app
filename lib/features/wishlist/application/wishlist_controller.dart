import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_change_source.dart';
import 'package:mobishop_store_app/features/wishlist/domain/repositories/wishlist_repository.dart';

enum WishlistStatus { initial, loading, ready, empty, failure }

class WishlistController extends ChangeNotifier {
  WishlistController({
    required this.repository,
    required this.catalogRepository,
    bool listenForChanges = true,
  }) {
    if (!listenForChanges) return;
    _wishlistSubscription = repository.productIdChanges.listen(
      (ids) => unawaited(_refreshAfterExternalSave(ids)),
    );
    _membershipSubscription = repository.wishlistMembershipChanges.listen(
      _onWishlistMembership,
    );
    if (catalogRepository is CatalogChangeSource) {
      _catalogSubscription = (catalogRepository as CatalogChangeSource)
          .catalogChanges
          .listen((_) => unawaited(load(background: true)));
    }
  }

  static const int _hydrationBatchSize = 100;

  final WishlistRepository repository;
  final CatalogRepository catalogRepository;

  WishlistStatus _status = WishlistStatus.initial;
  List<int> _productIds = const <int>[];
  List<CatalogProduct> _products = const <CatalogProduct>[];
  final Map<int, CatalogProduct> _pendingProducts = {};
  String? _loadError;
  String? _mutationError;
  bool _isMutating = false;
  bool _isDisposed = false;
  bool _productsNeedRefresh = false;
  int _requestSerial = 0;
  final _wishlistReader = Object();
  List<int>? _lastConfirmedMembership;
  Future<void> _mutationTail = Future<void>.value();
  StreamSubscription<int>? _catalogSubscription;
  StreamSubscription<List<int>>? _wishlistSubscription;
  StreamSubscription<WishlistMembership>? _membershipSubscription;

  void _onWishlistMembership(WishlistMembership membership) {
    final confirmed = membership.confirmed;
    final changed = !listEquals(confirmed, _lastConfirmedMembership);
    _lastConfirmedMembership = confirmed;
    _notify();
    if (confirmed != null &&
        changed &&
        membership.reader != null &&
        !identical(membership.reader, _wishlistReader)) {
      // Reads from another card can discover changes made on another device.
      unawaited(_refreshAfterExternalSave(confirmed, useConfirmedIds: true));
    }
  }

  Future<void> _refreshAfterExternalSave(
    List<int> ids, {
    bool useConfirmedIds = false,
  }) async {
    // Own mutations already update this list; cards on other tabs do not.
    await _mutationTail;
    if (_isDisposed || listEquals(_productIds, _normalizeIds(ids))) return;
    if (useConfirmedIds &&
        !listEquals(repository.wishlistMembership.confirmed, ids)) {
      return;
    }
    await _load(background: true, confirmedIds: useConfirmedIds ? ids : null);
  }

  WishlistStatus get status {
    if (_status == WishlistStatus.ready && productIds.isEmpty) {
      return WishlistStatus.empty;
    }
    if (_status == WishlistStatus.empty && products.isNotEmpty) {
      return WishlistStatus.ready;
    }
    return _status;
  }

  List<int> get productIds =>
      repository.wishlistMembership.visibleIds(_productIds);

  List<CatalogProduct> get products {
    final byId = {
      for (final item in _products) item.id: item,
      ..._pendingProducts,
    };
    return List<CatalogProduct>.unmodifiable(
      productIds.map((id) => byId[id]).whereType<CatalogProduct>(),
    );
  }

  String? get loadError => _loadError;
  String? get mutationError => _mutationError;
  bool get isMutating => _isMutating;
  bool get isEmpty => productIds.isEmpty;
  int get length => productIds.length;

  bool contains(int productId) => productIds.contains(productId);

  Future<void> load({bool background = false}) => _load(background: background);

  Future<void> _load({required bool background, List<int>? confirmedIds}) async {
    await _mutationTail;
    if (_isDisposed) {
      return;
    }
    final int serial = ++_requestSerial;
    _productsNeedRefresh = true;
    if (!background) _status = WishlistStatus.loading;
    _loadError = null;
    if (!background) _mutationError = null;
    _notify();

    try {
      final List<int> storedIds = _normalizeIds(
        confirmedIds ?? await repository.loadProductIdsForDisplay(
          reader: _wishlistReader,
        ),
      );
      if (!_canCommit(serial)) {
        return;
      }
      if (storedIds.isEmpty) {
        _productIds = const <int>[];
        _products = const <CatalogProduct>[];
        _productsNeedRefresh = false;
        _status = WishlistStatus.empty;
        _notify();
        return;
      }

      _productIds = List<int>.unmodifiable(storedIds);
      final List<CatalogProduct> hydrated = await _hydrate(storedIds);
      if (!_canCommit(serial)) {
        return;
      }
      final Map<int, CatalogProduct> byId = <int, CatalogProduct>{
        for (final CatalogProduct product in hydrated) product.id: product,
      };
      final List<int> availableIds = storedIds
          .where(byId.containsKey)
          .toList(growable: false);
      _productIds = List<int>.unmodifiable(storedIds);
      _products = List<CatalogProduct>.unmodifiable(
        availableIds.map((int productId) => byId[productId]!),
      );
      _productsNeedRefresh = false;
      _status = availableIds.isEmpty
          ? WishlistStatus.empty
          : WishlistStatus.ready;
      _notify();

      // Missing/temporarily unpublished catalog records are not evidence that
      // the customer removed them. Never erase saved IDs during hydration.
    } catch (error) {
      if (!_canCommit(serial)) {
        return;
      }
      _loadError = _messageFor(
        error,
        fallback: 'Unable to load your saved items. Please try again.',
      );
      if (!background) _status = WishlistStatus.failure;
      _notify();
    }
  }

  Future<void> refresh() => load();

  Future<bool> add(int productId, {CatalogProduct? product}) =>
      _enqueueMutation(() => _changeNow(productId, product: product, save: true));

  Future<bool> remove(int productId) =>
      _enqueueMutation(() => _changeNow(productId, save: false));

  Future<bool> toggle(int productId, {CatalogProduct? product}) =>
      _enqueueMutation(() => _changeNow(productId, product: product));

  Future<bool> _changeNow(int productId, {CatalogProduct? product, bool? save}) async {
    if (_isDisposed || productId <= 0) return false;
    _requestSerial++;
    _beginMutation();
    var changed = false;
    CatalogProduct? resolved;
    if (save == true && product != null && product.id == productId) {
      _pendingProducts[productId] = product;
    }
    try {
      final nextIds = await repository.updateProductIds((current) async {
        final exists = current.contains(productId);
        final shouldSave = save ?? !exists;
        if (exists == shouldSave) return current;
        if (shouldSave) {
          resolved = product?.id == productId
              ? product
              : await catalogRepository.getProduct(productId);
          if (resolved?.id != productId) {
            throw const WishlistStorageException(
              'The store returned the wrong product for this saved item.',
            );
          }
        }
        changed = true;
        return shouldSave
            ? <int>[productId, ...current]
            : current.where((id) => id != productId).toList();
      }, optimistic: save == null ? null : (productId: productId, saved: save));
      if (_isDisposed) return false;
      final byId = {for (final item in _products) item.id: item};
      if (resolved != null) byId[productId] = resolved!;
      _productIds = List<int>.unmodifiable(nextIds);
      _products = List<CatalogProduct>.unmodifiable(
        nextIds.map((id) => byId[id]).whereType<CatalogProduct>(),
      );
      _status = nextIds.isEmpty ? WishlistStatus.empty : WishlistStatus.ready;
      return changed && (save == null || nextIds.contains(productId) == save);
    } catch (error) {
      _mutationError = _messageFor(
        error,
        fallback: 'Unable to update saved items on your device.',
      );
      return false;
    } finally {
      _pendingProducts.remove(productId);
      _endMutation();
    }
  }

  Future<List<CatalogProduct>> _hydrate(List<int> productIds) async {
    final List<CatalogProduct> products = <CatalogProduct>[];
    for (
      int start = 0;
      start < productIds.length;
      start += _hydrationBatchSize
    ) {
      final int end = start + _hydrationBatchSize < productIds.length
          ? start + _hydrationBatchSize
          : productIds.length;
      final List<int> batch = productIds.sublist(start, end);
      for (int pageNumber = 1; pageNumber <= 100; pageNumber++) {
      final CatalogPage<CatalogProduct> page = await catalogRepository
          .getProducts(
            CatalogProductQuery(
              page: pageNumber,
              includeIds: batch,
              perPage: batch.length,
              sort: CatalogSort.includeOrder,
            ),
          );
      final Set<int> requestedIds = batch.toSet();
      products.addAll(
        page.items.where(
          (CatalogProduct product) => requestedIds.contains(product.id),
        ),
      );
      if (!page.hasNextPage) break;
      if (pageNumber == 100 || page.items.isEmpty) {
        throw const WishlistStorageException('Unable to load all saved items. Please try again.');
      }
      }
    }
    return List<CatalogProduct>.unmodifiable(products);
  }

  Future<bool> _enqueueMutation(Future<bool> Function() action) {
    final Completer<bool> completer = Completer<bool>();
    _mutationTail = _mutationTail.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  void _beginMutation() {
    _isMutating = true;
    _mutationError = null;
    _notify();
  }

  void _endMutation() {
    if (_isDisposed) {
      return;
    }
    _isMutating = false;
    _notify();
    // A mutation invalidates a pending hydration even when its save fails.
    if (_productsNeedRefresh) unawaited(load(background: true));
  }

  void clearMutationError() {
    if (_mutationError == null) {
      return;
    }
    _mutationError = null;
    _notify();
  }

  static List<int> _normalizeIds(Iterable<int> productIds) {
    final LinkedHashSet<int> result = LinkedHashSet<int>();
    for (final int productId in productIds) {
      if (productId > 0) {
        result.add(productId);
      }
    }
    return List<int>.unmodifiable(result);
  }

  static String _messageFor(Object error, {required String fallback}) {
    if (error is WishlistStorageException && error.message.trim().isNotEmpty) {
      return error.message.trim();
    }
    if (error is CatalogRepositoryException &&
        error.message.trim().isNotEmpty) {
      return error.message.trim();
    }
    return fallback;
  }

  bool _canCommit(int serial) => !_isDisposed && serial == _requestSerial;

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _requestSerial++;
    _catalogSubscription?.cancel();
    _wishlistSubscription?.cancel();
    _membershipSubscription?.cancel();
    super.dispose();
  }
}
