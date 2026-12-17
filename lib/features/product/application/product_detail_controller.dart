import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:mobishop_store_app/core/network/store_api_exception.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_attribute.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_variation.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_change_source.dart';

enum ProductDetailStatus { initial, loading, success, empty, failure }

@immutable
class ProductOptionValue {
  const ProductOptionValue({required this.value, required this.label});

  final String value;
  final String label;
}

@immutable
class ProductOptionGroup {
  const ProductOptionGroup({
    required this.key,
    required this.label,
    required this.values,
  });

  final String key;
  final String label;
  final List<ProductOptionValue> values;

  bool get isColor => isColorAttribute(key, label);

  bool get isSize => RegExp(
    r'size|مقاس|taille|talla',
    caseSensitive: false,
  ).hasMatch('$key $label');
}

@immutable
class ProductPurchaseSelection {
  ProductPurchaseSelection({
    required this.productId,
    required this.quantity,
    required Map<String, String> selectedAttributes,
    this.variationId,
  }) : selectedAttributes = Map<String, String>.unmodifiable(
         selectedAttributes,
       );

  final int productId;
  final int? variationId;
  final int quantity;
  final Map<String, String> selectedAttributes;
}

typedef ProductAddToCartCallback =
    Future<void> Function(ProductPurchaseSelection selection);

/// A definitive rejection of the quantity in this add attempt.
class ProductStockUnavailable implements Exception {
  const ProductStockUnavailable();
}

class ProductDetailController extends ChangeNotifier {
  ProductDetailController({required this.repository, required this.productId}) {
    if (repository is CatalogChangeSource) {
      _catalogSubscription = (repository as CatalogChangeSource).catalogChanges
          .listen((_) {
            if (_isDisposed) return;
            if (_isAdding) {
              _reloadAfterAdd = true;
              return;
            }
            unawaited(load(preserveSelection: true, preserveAddError: true));
          });
    }
  }

  final CatalogRepository repository;
  final int productId;

  ProductDetailStatus _status = ProductDetailStatus.initial;
  CatalogProduct? _product;
  List<CatalogVariation> _variations = const <CatalogVariation>[];
  Map<String, String> _selectedAttributes = const <String, String>{};
  // Reuse immutable option data until product or variation enrichment changes.
  List<ProductOptionGroup>? _optionGroups;
  final _attributeKeys = Map<CatalogVariationAttribute, String>.identity();
  CatalogVariation? _matchedVariation;
  bool _matchResolved = false;

  void _replaceVariations(List<CatalogVariation> variations) {
    _variations = variations;
    _optionGroups = null;
    _attributeKeys.clear();
    _matchedVariation = null;
    _matchResolved = false;
  }

  // Quantity selectors listen to the controller. Page sections only need
  // changes to product data, selection, purchase state or errors.
  final _detailRevision = ValueNotifier<int>(0);
  Listenable get detailChanges => _detailRevision;

  int _quantity = 1;
  String? _loadError;
  String? _addError;
  bool _stockRejected = false;
  bool _recentlyAdded = false;
  Timer? _feedbackTimer;
  bool _isAdding = false;
  bool _reloadAfterAdd = false;
  bool _isDisposed = false;
  int _requestSerial = 0;
  StreamSubscription<int>? _catalogSubscription;

  ProductDetailStatus get status => _status;
  CatalogProduct? get product => _product;
  List<CatalogVariation> get variations => _variations;
  Map<String, String> get selectedAttributes =>
      UnmodifiableMapView<String, String>(_selectedAttributes);

  /// Customer-facing labels, kept separate from the values used for purchasing.
  Map<String, String> get selectedAttributeLabels {
    final labels = <String, String>{..._selectedAttributes};
    for (final group in optionGroups) {
      final selected = _selectedAttributes[group.key];
      for (final option in group.values) {
        if (option.value == selected) {
          labels[group.key] = option.label;
          break;
        }
      }
    }
    return UnmodifiableMapView<String, String>(labels);
  }

  int get quantity => _quantity;

  bool get canIncreaseQuantity => canAddToCart && _quantity < _quantityLimit;
  bool get canDecreaseQuantity => !_isAdding && _quantity > 1;

  /// A known orderable quantity for the selected combination.
  int? get selectedVariationAvailableQuantity {
    final CatalogProduct? current = _product;
    final CatalogVariation? variation = selectedVariation;
    if (current == null ||
        variation == null ||
        !variation.isInStock ||
        !variation.isPurchasable) {
      return null;
    }
    return _knownQuantityLimit(current, variation);
  }

  int get _quantityLimit {
    final CatalogProduct? current = _product;
    if (current == null) return 99;
    return _knownQuantityLimit(current, selectedVariation) ?? 99;
  }

  int? _knownQuantityLimit(
    CatalogProduct product,
    CatalogVariation? variation,
  ) {
    if (product.soldIndividually || (variation?.soldIndividually ?? false)) {
      return 1;
    }
    final int? maximum = product.hasVariations
        ? variation?.maxPurchaseQuantity
        : product.maxPurchaseQuantity;
    return maximum?.clamp(1, 99);
  }

  String? get loadError => _loadError;
  String? get addError => _addError;
  bool get stockRejected => _stockRejected;
  bool get recentlyAdded => _recentlyAdded;
  bool get isAdding => _isAdding;

  List<ProductOptionGroup> get optionGroups =>
      _optionGroups ??= _buildOptionGroups();

  bool get selectionComplete => optionGroups.every(
    (ProductOptionGroup group) =>
        _selectedAttributes[group.key]?.isNotEmpty ?? false,
  );

  CatalogVariation? get selectedVariation {
    if (!_matchResolved) {
      _matchedVariation = _findSelectedVariation();
      _matchResolved = true;
    }
    return _matchedVariation;
  }

  CatalogVariation? _findSelectedVariation() {
    final CatalogProduct? currentProduct = _product;
    if (currentProduct == null || !currentProduct.hasVariations) {
      return null;
    }
    if (!selectionComplete) {
      return null;
    }

    for (final CatalogVariation variation in _variations) {
      if (_variationMatches(variation, _selectedAttributes)) {
        return variation;
      }
    }
    return null;
  }

  CatalogMoney? get displayedPrice =>
      selectedVariation?.prices ?? _product?.prices;

  CatalogImage? get selectedImage {
    final exactImage = selectedVariation?.image;
    if (exactImage != null && exactImage.source.toString().isNotEmpty) {
      return exactImage;
    }
    // Show the chosen color immediately, while size selection still controls
    // price and purchase eligibility. Never borrow another color's image.
    for (final group in optionGroups) {
      final value = _selectedAttributes[group.key];
      if (group.isColor && value != null && value.isNotEmpty) {
        final image = imageForOption(group.key, value);
        if (image != null) return image;
      }
    }
    return null;
  }

  /// Use the source variation image for this option, never another color's
  /// product image. Prefer a match for the other currently selected options.
  CatalogImage? imageForOption(String key, String value) {
    final group = _findOptionGroup(_canonicalAttributeKey(key));
    if (group == null) return null;
    final option = <String, String>{group.key: value};
    final selection = <String, String>{..._selectedAttributes, ...option};
    CatalogImage? fallback;
    for (final variation in _variations) {
      final image = variation.image;
      if (image == null ||
          image.source.toString().isEmpty ||
          !variation.attributes.any(
            (attribute) =>
                _variationAttributeKey(attribute) == group.key &&
                attribute.value.trim().isNotEmpty &&
                _attributeValuesMatch(group.key, value, attribute.value),
          )) {
        continue;
      }
      fallback ??= image;
      if (_variationMatches(variation, selection)) return image;
    }
    if (fallback != null || !group.isColor) return fallback;

    // WooCommerce may omit every variation of a sold-out color. A photo
    // on a term is for display only and must never create a variation.
    final selected = _normalize(value);
    for (final attribute
        in _product?.attributes ?? const <CatalogProductAttribute>[]) {
      if (_productAttributeKey(attribute) != group.key) continue;
      for (final term in attribute.terms) {
        if (_normalize(term.slug) == selected ||
            (term.slug.isEmpty && _normalize(term.name) == selected)) {
          return term.image;
        }
      }
    }
    return null;
  }

  bool get canAddToCart {
    final CatalogProduct? currentProduct = _product;
    if (_status != ProductDetailStatus.success ||
        currentProduct == null ||
        _isAdding ||
        _quantity < 1) {
      return false;
    }

    if (!currentProduct.hasVariations) {
      return currentProduct.isPurchasable && currentProduct.isInStock;
    }

    final CatalogVariation? variation = selectedVariation;
    return variation != null && variation.isPurchasable && variation.isInStock;
  }

  Future<void> load({
    bool preserveSelection = false,
    bool preserveAddError = false,
  }) async {
    final int serial = ++_requestSerial;
    if (productId <= 0) {
      _commitUnavailable(serial);
      return;
    }

    final bool background = preserveSelection && _product != null;
    if (!background) _status = ProductDetailStatus.loading;
    _loadError = null;
    if (!preserveAddError) _clearAddFeedback();
    _notify();

    try {
      final CatalogProduct loadedProduct = await repository.getProduct(
        productId,
      );
      if (!_canCommit(serial)) {
        return;
      }

      // The customer can change quantity/options during a background read.
      // Preserve their latest selection at commit, not a request-time snapshot.
      final Map<String, String> selectionToKeep = _selectedAttributes;
      final int quantityToKeep = _quantity;
      _product = loadedProduct;
      _replaceVariations(
        List<CatalogVariation>.unmodifiable(loadedProduct.variations),
      );
      _selectedAttributes = preserveSelection
          ? Map<String, String>.unmodifiable({
              for (final entry in selectionToKeep.entries)
                if (_findOptionGroup(
                      entry.key,
                    )?.values.any((option) => option.value == entry.value) ??
                    false)
                  entry.key: entry.value,
            })
          : const <String, String>{};
      _quantity = preserveSelection
          ? quantityToKeep.clamp(1, _quantityLimit)
          : 1;
      _status = ProductDetailStatus.success;
      _notify();

      // The Store API already embeds the variation ids and attributes in the
      // product response. Render that native product page immediately, then
      // enrich stock, prices and images without keeping the whole screen on a
      // loading spinner while extra network requests finish.
      if (loadedProduct.hasVariations) {
        _loadDetailedVariations(serial);
      }
    } on CatalogRepositoryException catch (error) {
      // A confirmed removal or channel restriction must also close an
      // already visible item. Only transient refresh failures keep it usable.
      if (error.kind == StoreApiFailureKind.notFound ||
          error.kind == StoreApiFailureKind.unauthorized) {
        _commitUnavailable(serial);
        return;
      }
      _commitFailure(serial, error.message, preserveProduct: background);
    } catch (_) {
      _commitFailure(
        serial,
        'Unable to load this product. Please try again.',
        preserveProduct: background,
      );
    }
  }

  Future<void> _loadDetailedVariations(int serial) async {
    try {
      final List<CatalogVariation> detailedVariations = await repository
          .getVariations(productId);
      if (!_canCommit(serial) || detailedVariations.isEmpty) {
        return;
      }
      _replaceVariations(_mergeDetailedVariations(detailedVariations));
      _quantity = _quantity.clamp(1, _quantityLimit);
      _notify();
    } catch (_) {
      // The product response remains usable when optional variation
      // enrichment is unavailable or blocked by store security rules.
    }
  }

  void selectOption(String key, String value) {
    if (_status != ProductDetailStatus.success) {
      return;
    }
    final String normalizedKey = _canonicalAttributeKey(key);
    final ProductOptionGroup? group = _findOptionGroup(normalizedKey);
    if (group == null ||
        !group.values.any((ProductOptionValue item) => item.value == value) ||
        !isOptionAvailable(group.key, value)) {
      return;
    }

    final Map<String, String> next = <String, String>{
      ..._selectedAttributes,
      group.key: value,
    };
    if (group.isColor && _selectedAttributes[group.key] != value) {
      for (final optionGroup in optionGroups) {
        if (optionGroup.isSize) next.remove(optionGroup.key);
      }
    }
    if (mapEquals(next, _selectedAttributes)) {
      return;
    }
    _selectedAttributes = Map<String, String>.unmodifiable(next);
    _matchResolved = false;
    _quantity = _quantity.clamp(1, _quantityLimit);
    _clearAddFeedback();
    _notify();
  }

  bool isOptionAvailable(String key, String value) {
    if (_variations.isEmpty) {
      return _product?.isInStock ?? false;
    }
    final ProductOptionGroup? group = _findOptionGroup(_normalize(key));
    if (group == null) {
      return false;
    }
    final Map<String, String> proposed = <String, String>{
      ..._selectedAttributes,
      group.key: value,
    };
    // A size selection must never prevent switching to another stocked color.
    if (group.isColor) {
      for (final optionGroup in optionGroups) {
        if (optionGroup.isSize) proposed.remove(optionGroup.key);
      }
    }
    return _variations.any(
      (CatalogVariation variation) =>
          variation.isPurchasable &&
          variation.isInStock &&
          _variationMatches(variation, proposed),
    );
  }

  void incrementQuantity() => setQuantity(_quantity + 1);

  void decrementQuantity() => setQuantity(_quantity - 1);

  void setQuantity(int value) {
    if (_isAdding) return;
    final int next = value.clamp(1, _quantityLimit);
    if (_quantity == next) {
      return;
    }
    _quantity = next;
    final clearedFeedback = _addError != null || _recentlyAdded;
    _clearAddFeedback();
    _notify(quantityOnly: !clearedFeedback);
  }

  Future<bool> addToCart(
    ProductAddToCartCallback? callback, {
    bool showConfirmation = false,
  }) async {
    if (callback == null || !canAddToCart || _product == null) {
      return false;
    }

    final CatalogVariation? variation = selectedVariation;
    _isAdding = true;
    _clearAddFeedback();
    _notify();
    try {
      await callback(
        ProductPurchaseSelection(
          productId: _product!.id,
          variationId: variation?.id,
          quantity: _quantity,
          selectedAttributes: _selectedAttributes,
        ),
      );
      if (!_isDisposed && showConfirmation) {
        _recentlyAdded = true;
        _expireFeedback(const Duration(seconds: 2));
      }
      return true;
    } on ProductStockUnavailable {
      if (!_isDisposed) {
        _stockRejected = true;
        _addError = 'This quantity is unavailable.';
        _expireFeedback(const Duration(seconds: 3));
      }
      return false;
    } catch (error) {
      final String message = _cleanActionError(error);
      _addError = message.isEmpty
          ? 'Unable to add this item to the cart.'
          : message;
      return false;
    } finally {
      _isAdding = false;
      _notify();
      if (_reloadAfterAdd && !_isDisposed) {
        _reloadAfterAdd = false;
        unawaited(load(preserveSelection: true, preserveAddError: true));
      }
    }
  }

  static String _cleanActionError(Object error) {
    return error
        .toString()
        .replaceFirst(RegExp(r'^(Bad state|Exception):\s*'), '')
        .replaceAll('&quot;', '"')
        .replaceAll('&amp;', '&')
        .replaceAll('&#039;', "'")
        .trim();
  }

  void _expireFeedback(Duration duration) {
    _feedbackTimer?.cancel();
    _feedbackTimer = Timer(duration, () {
      _clearAddFeedback();
      _notify();
    });
  }

  void _clearAddFeedback() {
    _feedbackTimer?.cancel();
    _feedbackTimer = null;
    _addError = null;
    _stockRejected = false;
    _recentlyAdded = false;
  }

  void clearAddError() {
    if (_addError == null) {
      return;
    }
    _clearAddFeedback();
    _notify();
  }

  void _commitUnavailable(int serial) {
    if (!_canCommit(serial)) return;
    _product = null;
    _status = ProductDetailStatus.empty;
    _replaceVariations(const <CatalogVariation>[]);
    _selectedAttributes = const <String, String>{};
    _quantity = 1;
    _loadError = null;
    _clearAddFeedback();
    _notify();
  }

  void _commitFailure(
    int serial,
    String message, {
    bool preserveProduct = false,
  }) {
    if (!_canCommit(serial)) {
      return;
    }
    if (!preserveProduct) {
      _product = null;
      _replaceVariations(const <CatalogVariation>[]);
      _selectedAttributes = const <String, String>{};
    }
    _loadError = message.trim().isEmpty
        ? 'Unable to load this product. Please try again.'
        : message.trim();
    if (!preserveProduct) _status = ProductDetailStatus.failure;
    _notify();
  }

  List<ProductOptionGroup> _buildOptionGroups() {
    final CatalogProduct? currentProduct = _product;
    if (currentProduct == null || !currentProduct.hasVariations) {
      return const <ProductOptionGroup>[];
    }

    final Map<String, _MutableOptionGroup> groups =
        <String, _MutableOptionGroup>{};
    for (final CatalogProductAttribute attribute
        in currentProduct.attributes.where(
          (CatalogProductAttribute item) => item.hasVariations,
        )) {
      final String key = _productAttributeKey(attribute);
      if (key.isEmpty) {
        continue;
      }
      final _MutableOptionGroup group = groups.putIfAbsent(
        key,
        () => _MutableOptionGroup(label: attribute.name.trim()),
      );
      for (final CatalogAttributeTerm term in attribute.terms) {
        final String value = term.slug.trim().isNotEmpty
            ? term.slug.trim()
            : term.name.trim();
        if (value.isNotEmpty) {
          group.add(value, term.name.trim().isEmpty ? value : term.name.trim());
        }
      }
    }

    for (final CatalogVariation variation in _variations) {
      for (final CatalogVariationAttribute attribute in variation.attributes) {
        final String value = attribute.value.trim();
        if (value.isEmpty) {
          continue;
        }
        final String key = _variationAttributeKey(attribute);
        if (key.isEmpty || _isBrokenTaxonomyKey(key)) {
          continue;
        }
        final _MutableOptionGroup group = groups.putIfAbsent(
          key,
          () => _MutableOptionGroup(label: attribute.name.trim()),
        );
        final ProductOptionValue canonical = _canonicalOptionValue(key, value);
        group.add(canonical.value, canonical.label);
      }
    }

    return List<ProductOptionGroup>.unmodifiable(
      groups.entries.map(
        (MapEntry<String, _MutableOptionGroup> entry) => ProductOptionGroup(
          key: entry.key,
          label: entry.value.label.isEmpty ? entry.key : entry.value.label,
          values: List<ProductOptionValue>.unmodifiable(
            entry.value.values.entries.map(
              (MapEntry<String, String> value) =>
                  ProductOptionValue(value: value.key, label: value.value),
            ),
          ),
        ),
      ),
    );
  }

  List<CatalogVariation> _mergeDetailedVariations(
    List<CatalogVariation> detailedVariations,
  ) {
    final Map<int, CatalogVariation> embeddedById = <int, CatalogVariation>{
      for (final CatalogVariation variation in _variations)
        variation.id: variation,
    };
    final LinkedHashMap<int, CatalogVariation> merged =
        LinkedHashMap<int, CatalogVariation>.from(embeddedById);

    for (final CatalogVariation detailed in detailedVariations) {
      final CatalogVariation? embedded = embeddedById[detailed.id];
      final List<CatalogVariationAttribute> attributes =
          embedded != null && embedded.attributes.isNotEmpty
          ? embedded.attributes
          : detailed.attributes
                .where(
                  (CatalogVariationAttribute attribute) =>
                      !_isBrokenTaxonomyKey(_variationAttributeKey(attribute)),
                )
                .toList(growable: false);
      merged[detailed.id] = CatalogVariation(
        id: detailed.id,
        attributes: List<CatalogVariationAttribute>.unmodifiable(attributes),
        isPurchasable: detailed.isPurchasable,
        isInStock: detailed.isInStock,
        ean: detailed.ean ?? embedded?.ean,
        soldIndividually:
            detailed.soldIndividually || (embedded?.soldIndividually ?? false),
        maxPurchaseQuantity:
            detailed.maxPurchaseQuantity ?? embedded?.maxPurchaseQuantity,
        prices: detailed.prices ?? embedded?.prices,
        image: detailed.image ?? embedded?.image,
      );
    }
    return List<CatalogVariation>.unmodifiable(merged.values);
  }

  ProductOptionGroup? _findOptionGroup(String normalizedKey) {
    final String canonicalKey = _canonicalAttributeKey(normalizedKey);
    for (final ProductOptionGroup group in optionGroups) {
      if (_canonicalAttributeKey(group.key) == canonicalKey) {
        return group;
      }
    }
    return null;
  }

  bool _variationMatches(
    CatalogVariation variation,
    Map<String, String> selections,
  ) {
    for (final MapEntry<String, String> selection in selections.entries) {
      CatalogVariationAttribute? matchingAttribute;
      for (final CatalogVariationAttribute attribute in variation.attributes) {
        if (_variationAttributeKey(attribute) == selection.key) {
          matchingAttribute = attribute;
          break;
        }
      }
      if (matchingAttribute == null || matchingAttribute.value.trim().isEmpty) {
        continue;
      }
      if (!_attributeValuesMatch(
        selection.key,
        selection.value,
        matchingAttribute.value,
      )) {
        return false;
      }
    }
    return true;
  }

  bool _attributeValuesMatch(
    String key,
    String selectedValue,
    String variationValue,
  ) {
    final String normalizedVariation = _normalize(variationValue);
    if (_normalize(selectedValue) == normalizedVariation) {
      return true;
    }

    final CatalogProduct? currentProduct = _product;
    if (currentProduct == null) {
      return false;
    }
    for (final CatalogProductAttribute attribute in currentProduct.attributes) {
      if (_productAttributeKey(attribute) != key) {
        continue;
      }
      for (final CatalogAttributeTerm term in attribute.terms) {
        if (_normalize(term.slug) == _normalize(selectedValue) &&
            _normalize(term.name) == normalizedVariation) {
          return true;
        }
      }
    }
    return false;
  }

  ProductOptionValue _canonicalOptionValue(String key, String rawValue) {
    final CatalogProduct? currentProduct = _product;
    if (currentProduct != null) {
      for (final CatalogProductAttribute attribute
          in currentProduct.attributes) {
        if (_productAttributeKey(attribute) != key) {
          continue;
        }
        for (final CatalogAttributeTerm term in attribute.terms) {
          if (_normalize(term.slug) == _normalize(rawValue) ||
              _normalize(term.name) == _normalize(rawValue)) {
            final String value = term.slug.trim().isNotEmpty
                ? term.slug.trim()
                : term.name.trim();
            final String label = term.name.trim().isNotEmpty
                ? term.name.trim()
                : value;
            return ProductOptionValue(value: value, label: label);
          }
        }
      }
    }
    return ProductOptionValue(value: rawValue, label: rawValue);
  }

  String _productAttributeKey(CatalogProductAttribute attribute) {
    final String taxonomy = _canonicalAttributeKey(attribute.taxonomy);
    return taxonomy.isNotEmpty
        ? taxonomy
        : _canonicalAttributeKey(attribute.name);
  }

  String _variationAttributeKey(CatalogVariationAttribute attribute) =>
      _attributeKeys[attribute] ??= _resolveVariationKey(attribute);

  String _resolveVariationKey(CatalogVariationAttribute attribute) {
    final String taxonomy = _canonicalAttributeKey(attribute.taxonomy);
    final String name = _canonicalAttributeKey(attribute.name);
    final CatalogProduct? currentProduct = _product;
    if (currentProduct != null) {
      for (final CatalogProductAttribute productAttribute
          in currentProduct.attributes) {
        final String productTaxonomy = _canonicalAttributeKey(
          productAttribute.taxonomy,
        );
        final String productName = _canonicalAttributeKey(
          productAttribute.name,
        );
        if ((taxonomy.isNotEmpty && taxonomy == productTaxonomy) ||
            (name.isNotEmpty && name == productName)) {
          return _productAttributeKey(productAttribute);
        }
      }
    }
    return taxonomy.isNotEmpty ? taxonomy : name;
  }

  /// WooCommerce stores non-Latin attribute taxonomies URL encoded. Some
  /// extensions strip only the percent signs, so the same Arabic taxonomy can
  /// arrive as both `pa_المقاس` and `pa_d8a7d984...`. Canonicalizing the wire
  /// representation prevents a duplicate option group from being rendered.
  static String _canonicalAttributeKey(String source) {
    String value = _normalize(source);
    if (value.isEmpty) {
      return '';
    }
    if (value.contains('%')) {
      try {
        value = Uri.decodeComponent(value);
      } on FormatException {
        // Keep the original key when a third-party plugin sends malformed
        // escaping; it remains safe and can still match by its display name.
      }
    }

    const String prefix = 'pa_';
    if (!value.startsWith(prefix)) {
      return value;
    }
    final String compactHex = value.substring(prefix.length);
    if (compactHex.length < 4 ||
        compactHex.length.isOdd ||
        !RegExp(r'^[0-9a-f]+$').hasMatch(compactHex)) {
      return value;
    }
    try {
      final List<int> bytes = <int>[
        for (int index = 0; index < compactHex.length; index += 2)
          int.parse(compactHex.substring(index, index + 2), radix: 16),
      ];
      final String decoded = utf8.decode(bytes).trim().toLowerCase();
      return decoded.isEmpty ? value : '$prefix$decoded';
    } on FormatException {
      return value;
    }
  }

  static bool _isBrokenTaxonomyKey(String key) {
    final String value = _normalize(key);
    return value == 'pa_' || value == 'attribute_pa_';
  }

  static String _normalize(String source) => source.trim().toLowerCase();

  bool _canCommit(int serial) => !_isDisposed && serial == _requestSerial;

  void _notify({bool quantityOnly = false}) {
    if (!_isDisposed) {
      if (!quantityOnly) _detailRevision.value++;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _requestSerial++;
    _feedbackTimer?.cancel();
    _catalogSubscription?.cancel();
    _detailRevision.dispose();
    super.dispose();
  }
}

class _MutableOptionGroup {
  _MutableOptionGroup({required this.label});

  final String label;
  final Set<String> _seen = <String>{};
  final LinkedHashMap<String, String> values = LinkedHashMap<String, String>();

  void add(String value, String label) {
    final String normalized = value.trim().toLowerCase();
    if (normalized.isEmpty || !_seen.add(normalized)) {
      return;
    }
    values[value] = label;
  }
}
