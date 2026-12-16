import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import '../../features/home/data/home_read_session.dart';
import 'dart:math' as math;

import '../../features/catalog/data/repositories/shopify_catalog_repository.dart';
import '../../features/catalog/domain/entities/catalog_category.dart';
import '../../features/catalog/domain/entities/catalog_page.dart';
import '../../features/catalog/domain/entities/catalog_product.dart';
import '../../features/catalog/domain/queries/catalog_category_query.dart';
import '../../features/catalog/domain/queries/catalog_product_query.dart';
import '../../features/catalog/domain/repositories/catalog_repository.dart';
import '../../features/home/data/models/home_block_model.dart';
import '../../features/home/data/models/home_layout_model.dart';
import '../../features/home/domain/entities/home_block.dart';
import '../../features/home/domain/entities/home_layout.dart';

/// Public selectors retain saved source semantics. Platform-specific modes
/// are additionally constrained by the bundle's bound commerce platform.
void validateCatalogQuery58(
  Map<String, dynamic> query, {
  required bool categories,
}) {
  final kind = categories ? 'categories' : 'products';
  final mode = query['mode'];
  final keys = <String>{'kind', 'mode', 'limit', 'sort'};
  if (mode == 'ids') keys.add('ids');
  if (categories) {
    if (mode == 'parent') keys.add('parent_id');
    keys.add('hide_empty');
  } else {
    if (mode == 'category') keys.add('category_id');
    if (mode == 'brand') keys.add('brand_id');
    if (mode == 'search') keys.add('search');
  }
  if (query['kind'] != kind ||
      (categories
          ? !{'all', 'parent', 'ids'}.contains(mode)
          : !{
              'all',
              'latest',
              'featured',
              'on_sale',
              'best_selling',
              'top_rated',
              'ids',
              'category',
              'brand',
              'search',
            }.contains(mode)) ||
      query.keys.any((key) => !keys.contains(key)) ||
      query['limit'] is! int ||
      (query['limit'] as int) < 1 ||
      (query['limit'] as int) > 100 ||
      (query.containsKey('sort') &&
          !{'name', 'relevance', 'newest'}.contains(query['sort'])) ||
      (categories &&
          mode != 'ids' &&
          query['sort'] != null &&
          query['sort'] != 'name') ||
      (categories &&
          query.containsKey('hide_empty') &&
          query['hide_empty'] is! bool)) {
    throw _unsupported();
  }
  if (categories &&
      mode == 'parent' &&
      (query['parent_id'] is! int ||
          (query['parent_id'] as int) < 0 ||
          query['hide_empty'] is! bool)) {
    throw _unsupported();
  }
  if (categories && mode == 'ids' && query['hide_empty'] is! bool) {
    throw _unsupported();
  }
  if (!categories &&
      {
        'latest',
        'featured',
        'on_sale',
        'best_selling',
        'top_rated',
        'brand',
      }.contains(mode) &&
      query['sort'] != 'newest') {
    throw _unsupported();
  }
  if (mode == 'ids') {
    final ids = query['ids'];
    if (ids is! List ||
        ids.isEmpty ||
        ids.length > 100 ||
        ids.length != query['limit'] ||
        ids.any((id) => id is! int || id <= 0) ||
        ids.toSet().length != ids.length ||
        (query.containsKey('sort') && query['sort'] != 'relevance')) {
      throw _unsupported();
    }
  }
  if (mode == 'category' &&
      (query['category_id'] is! int || (query['category_id'] as int) <= 0)) {
    throw _unsupported();
  }
  if (mode == 'brand' &&
      (query['brand_id'] is! int || (query['brand_id'] as int) <= 0)) {
    throw _unsupported();
  }
  if (mode == 'search' &&
      (query['search'] is! String ||
          (query['search'] as String).trim().isEmpty ||
          (query['search'] as String).runes.length > 80)) {
    throw _unsupported();
  }
}

/// Independent sections' catalog reads overlap instead of running one after
/// another, but at most [_maxConcurrentCatalogReads] repository calls (list
/// reads, category reads or individual manual product detail reads) are ever
/// in flight for one hydration, bounding this Home's repository reads.
const _maxConcurrentCatalogReads = 3;

/// Initial hydration and later pages must keep the same ordering, including
/// the public contract's name ordering when no sort was saved.
CatalogSort homeCatalogSort58(Map<String, dynamic> query) =>
    switch (query['mode']) {
      'best_selling' => CatalogSort.popularity,
      'top_rated' => CatalogSort.rating,
      _ => switch (query['sort']) {
        'newest' => CatalogSort.newest,
        'relevance' => CatalogSort.relevance,
        _ => CatalogSort.name,
      },
    };

/// A store that ignores an unsupported brand selector must not show all products.
void validateHomeBrandProducts58(
  List<CatalogProduct> products,
  Map<String, dynamic> query,
) {
  if (query['mode'] == 'brand' &&
      products.any(
        (product) =>
            !product.brands.any((brand) => brand.id == query['brand_id']),
      )) {
    throw const FormatException(
      'Catalog returned products outside the selected brand.',
    );
  }
}

/// Share the exact page size and filter between hydration and pagination.
int homeProductBatchSize58(
  ProductGridBlock block,
  CatalogRepository repository, {
  int fallback = 20,
}) {
  final raw = block.catalogSettings?['products_per_page'];
  final number = raw is num ? raw.toDouble() : double.tryParse('$raw');
  final configured = number != null && number.isFinite
      ? number.clamp(1, 100).round()
      : fallback;
  final platformMaximum = repository is ShopifyCatalogRepository ? 20 : 100;
  return math.min(
    math.min(configured, platformMaximum),
    block.productLimit ?? 100,
  );
}

CatalogProductQuery homeProductQuery58(
  Map<String, dynamic> query, {
  required int page,
  required int perPage,
}) => CatalogProductQuery(
  page: page,
  perPage: perPage,
  homeCardsOnly: true,
  sort: homeCatalogSort58(query),
  featured: query['mode'] == 'featured' ? true : null,
  onSale: query['mode'] == 'on_sale' ? true : null,
  categoryIds: query['mode'] == 'category'
      ? [query['category_id'] as int]
      : const [],
  brandIds: query['mode'] == 'brand' ? [query['brand_id'] as int] : const [],
  search: query['mode'] == 'search' ? (query['search'] as String).trim() : '',
);

/// Owned by one frozen design. Only the parsed, empty layout is shared.
/// Hydration always builds a separate list for live sections and progress.
class SavedHomeTemplates58 {
  SavedHomeTemplates58(this.saved)
    : _plain = HomeLayoutModel.fromSavedSource(saved) {
    final raw = saved['blocks'] as List;
    if (_plain.blocks.length != raw.length) {
      throw const FormatException('Invalid saved Home block.');
    }
    // HomeBlockModel validates both languages even with no locale. Only
    // nonempty heading overrides can change a block between app languages.
    for (var i = 0; i < raw.length; i++) {
      final block = raw[i] as Map;
      final data = block['data'] as Map;
      for (final key in const [
        'title_ar',
        'title_en',
        'subtitle_ar',
        'subtitle_en',
      ]) {
        final text = data[key];
        if (text is String && text.trim().isNotEmpty) {
          _translated[i] = Map<String, dynamic>.from(block);
          break;
        }
      }
    }
    // Validate the saved locale eagerly before any catalog read.
    _layouts[_savedLocale] = _localized(_savedLocale);
  }

  final Map<String, dynamic> saved;
  final HomeLayout _plain;
  String get _savedLocale => _plain.locale;
  final _translated = <int, Map<String, dynamic>>{};
  final _layouts = <String, HomeLayout>{};

  HomeLayout _localized(String locale) {
    if (locale == _savedLocale && _translated.isEmpty) return _plain;
    final blocks = List<HomeBlock>.of(_plain.blocks);
    for (final entry in _translated.entries) {
      blocks[entry.key] = HomeBlockModel.fromJson(entry.value, locale: locale);
    }
    return HomeLayout(
      version: _plain.version,
      page: _plain.page,
      locale: locale,
      updatedAt: _plain.updatedAt,
      blocks: blocks,
    );
  }

  HomeLayout _forLocale(String locale) {
    if (locale != _savedLocale && !const {'ar', 'en'}.contains(locale)) {
      throw const FormatException(
        'APP_DESIGN_BUNDLE has no saved Home layout for this locale.',
      );
    }
    return _layouts.putIfAbsent(locale, () => _localized(locale));
  }
}

/// Use the real first page, including its filters and paging, so the viewport
/// joins the same public cache request. Never expand manual product lists
/// into detail requests during launch, or fetch additional sections here.
Future<List<String>> firstHomeCovers58(
  Map<String, dynamic> saved,
  CatalogRepository repository,
  void Function(String) onFirstPage, {
  SavedHomeTemplates58? templates,
}) async {
  for (final (index, raw) in (saved['blocks'] as List).indexed) {
    final json = Map<String, dynamic>.from(raw as Map);
    if (json['enabled'] != true ||
        json['catalog_query']?['kind'] != 'products') {
      continue;
    }
    final query = Map<String, dynamic>.from(json['catalog_query'] as Map);
    if (query['mode'] == 'ids') break;
    onFirstPage(json['id'] as String);
    final block = templates != null && identical(templates.saved, saved)
        ? templates._forLocale(templates._savedLocale).blocks[index]
        : HomeBlockModel.fromJson(json, locale: saved['locale'] as String);
    if (block is! ProductGridBlock && block is! ProductCarouselBlock) {
      return const [];
    }
    validateCatalogQuery58(query, categories: false);
    final grid = block is ProductGridBlock ? block : null;
    final paginates =
        grid != null && (grid.loadAll || grid.catalogSettings != null);
    final limit = query['limit'] as int;
    final request = homeProductQuery58(
      query,
      page: 1,
      perPage: paginates
          ? homeProductBatchSize58(grid, repository, fallback: limit)
          : limit,
    );
    final result = await _firstProductPage58(
      request,
      query,
      repository,
      paginates,
    );
    // Prefetch needs two URLs, not every gallery, price and badge on the page.
    return [
      for (final product in result.items.take(2))
        (product.primaryImage?.compactVariant ??
                    product.primaryImage?.cardSource)
                ?.toString() ??
            '',
    ];
  }
  return const [];
}

/// Only accepts sections while their original layout is still being read.
class HomeDemandBatch {
  bool Function(String)? _start;
  bool tryStart(String id) => _start?.call(id) ?? false;
}

Future<HomeLayout> hydrateSavedHome58(
  Map<String, dynamic> saved,
  CatalogRepository repository, {
  required String locale,
  SavedHomeTemplates58? templates,
  void Function(HomeLayout)? onProgress,
  bool Function()? isActive,
  bool Function(String blockId)? hasCatalogDemand,
  HomeDemandBatch? demandBatch,
  Object? catalogDesignIdentity,
  HomeLayout? reuseCatalogFrom,
}) async {
  final source = templates != null && identical(templates.saved, saved)
      ? templates
      : SavedHomeTemplates58(saved);
  final base = source._forLocale(locale);
  final rawBlocks = saved['blocks'] as List;
  final blocks = <HomeBlock>[];
  final queries = <int, Map<String, dynamic>>{};
  final reusable =
      reuseCatalogFrom != null &&
          identical(
            reuseCatalogFrom.catalogDesignIdentity,
            catalogDesignIdentity,
          ) &&
          reuseCatalogFrom.locale == locale
      ? reuseCatalogFrom.resolvedCatalogBlocks
      : const <String, HomeBlock>{};
  // Validate the complete selection before exposing any partial layout.
  for (var index = 0; index < rawBlocks.length; index++) {
    final json = Map<String, dynamic>.from(rawBlocks[index] as Map);
    final block = base.blocks[index];
    if (block.enabled && json.containsKey('catalog_query')) {
      final query = Map<String, dynamic>.from(json['catalog_query'] as Map);
      validateCatalogQuery58(query, categories: block is CategoryGridBlock);
      final cached = reusable[block.id];
      if (cached == null) queries[index] = query;
      blocks.add(cached ?? CatalogLoadingBlock(block));
    } else {
      blocks.add(block);
    }
  }
  HomeLayout snapshot() => HomeLayout(
    version: base.version,
    page: base.page,
    locale: locale,
    updatedAt: base.updatedAt,
    catalogDesignIdentity: catalogDesignIdentity,
    blocks: List<HomeBlock>.unmodifiable(blocks),
  );
  onProgress?.call(snapshot());
  final limiter = _CatalogReadLimiter(_maxConcurrentCatalogReads, isActive);
  Object? fatalError;

  // A shopper can reach a new row before an older one finishes. All
  // requests belong to this hydration and share its limiter and deduplication.
  final waiting = <String, int>{};
  final settled = Completer<void>();
  var pending = 0;

  Future<void> resolve(int index) async {
    final block = (blocks[index] as CatalogLoadingBlock).original;
    final query = queries[index]!;
    try {
      blocks[index] = await _hydrateCatalogBlock58(
        block,
        query,
        repository,
        limiter,
      );
    } on Object catch (error, stackTrace) {
      if (!HomeReadSession.isTransient(error)) {
        // A non-transient failure is already fatal; stop handing further
        // queued reads to the limiter. In-flight reads still settle.
        fatalError ??= error;
        limiter.stop(error, stackTrace);
        rethrow;
      }
      blocks[index] = CatalogUnavailableBlock(block);
    }
    if (fatalError == null) onProgress?.call(snapshot());
  }

  void start(int index) {
    pending++;
    unawaited(
      resolve(index).then<void>(
        (_) {
          if (--pending == 0 && !settled.isCompleted) settled.complete();
        },
        onError: (Object error, StackTrace stack) {
          if (!settled.isCompleted) settled.completeError(error, stack);
        },
      ),
    );
  }

  for (final index in queries.keys) {
    final id = blocks[index].id;
    if (hasCatalogDemand?.call(id) == false) {
      waiting[id] = index;
    } else {
      start(index);
    }
  }
  if (pending == 0) return snapshot();
  demandBatch?._start = (id) {
    if (settled.isCompleted ||
        fatalError != null ||
        isActive?.call() == false) {
      return false;
    }
    final index = waiting.remove(id);
    if (index == null) return false;
    start(index);
    return true;
  };
  try {
    await settled.future;
    return snapshot();
  } finally {
    demandBatch?._start = null;
  }
}

Future<CatalogPage<CatalogProduct>> _firstProductPage58(
  CatalogProductQuery request,
  Map<String, dynamic> query,
  CatalogRepository repository,
  bool paginates,
) async {
  final result = await (paginates && repository is ShopifyCatalogRepository
      ? repository.getHomeProducts(request, after: null)
      : repository.getProducts(request));
  validateHomeBrandProducts58(result.items, query);
  return result;
}

Future<HomeBlock> _hydrateCatalogBlock58(
  HomeBlock block,
  Map<String, dynamic> query,
  CatalogRepository repository,
  _CatalogReadLimiter limiter,
) async {
  if (block is CategoryGridBlock) {
    validateCatalogQuery58(query, categories: true);
    final result = await limiter.shared(
      'categories:${jsonEncode(SplayTreeMap<String, dynamic>.from(query))}',
      () => repository.getCategories(
        CatalogCategoryQuery(
          perPage: query['limit'] as int,
          hideEmpty: query['hide_empty'] == true,
          parentId: query['mode'] == 'parent'
              ? query['parent_id'] as int
              : null,
          includeIds: query['mode'] == 'ids'
              ? (query['ids'] as List).cast<int>()
              : const [],
          sort: query['mode'] == 'ids'
              ? CatalogCategorySort.include
              : CatalogCategorySort.name,
        ),
      ),
    );
    if (query['mode'] == 'ids') {
      final ids = (query['ids'] as List).cast<int>();
      if (result.items.any((item) => !ids.contains(item.id)) ||
          result.items.map((item) => item.id).toSet().length !=
              result.items.length) {
        throw const FormatException('Catalog returned unselected categories.');
      }
      final items = [...result.items]
        ..sort((a, b) => ids.indexOf(a.id).compareTo(ids.indexOf(b.id)));
      return _categories(block, items);
    }
    return _categories(block, result.items);
  }
  validateCatalogQuery58(query, categories: false);
  final grid = block is ProductGridBlock ? block : null;
  final paginates =
      grid != null && (grid.loadAll || grid.catalogSettings != null);
  final initialSize = query['limit'] as int;
  final batch = paginates
      ? homeProductBatchSize58(grid, repository, fallback: initialSize)
      : initialSize;
  final CatalogPage<HomeProductItem> page;
  CatalogProductQuery? productQuery;
  if (query['mode'] == 'ids') {
    final ids = (query['ids'] as List).cast<int>();
    final total = paginates
        ? math.min(ids.length, grid.productLimit ?? ids.length)
        : ids.length;
    // Keep exact selection order while sharing the same limiter as every
    // other section. A paginated selection only needs its first batch now.
    final products = await Future.wait(
      ids
          .take(math.min(batch, total))
          .map(
            (id) => limiter.shared('product:$id', () async {
              final product = await repository.getProduct(id);
              if (product.id != id) {
                throw const FormatException(
                  'Catalog detail returned a different selected product.',
                );
              }
              return product;
            }),
          ),
    );
    page = CatalogPage<HomeProductItem>(
      items: List<HomeProductItem>.unmodifiable(
        products.map(homeProductFromCatalog),
      ),
      page: 1,
      perPage: batch,
      totalItems: total,
      totalPages: (total / batch).ceil(),
    );
  } else {
    final request = homeProductQuery58(query, page: 1, perPage: batch);
    final result = await limiter.shared(
      'products:${jsonEncode(request.toStoreApiQuery())}',
      () => _firstProductPage58(request, query, repository, paginates),
    );
    productQuery = request;
    page = result.map(homeProductFromCatalog);
  }
  return block is ProductCarouselBlock
      ? _carousel(block, page.items)
      : _grid(
          grid!,
          page.items,
          query,
          paginates
              ? HomeProductSeedPage(page, repository, query: productQuery)
              : null,
        );
}

/// Bounds concurrent catalog repository calls across one Home hydration.
/// Only the actual repository call is scheduled through this limiter (never
/// the surrounding per-section coordination), so nested scheduling cannot
/// deadlock: a section awaiting its own reads never itself occupies a slot.
class _CatalogReadLimiter {
  _CatalogReadLimiter(this._maxConcurrent, this._isActive);
  final int _maxConcurrent;
  final bool Function()? _isActive;
  int _active = 0;
  final Queue<Completer<bool>> _waiters = Queue<Completer<bool>>();
  bool _stopped = false;
  Object? _failure;
  StackTrace? _failureStack;
  // One hydration owns this cache: no stale results across refresh, merchant,
  // locale, login or publication changes. Repeated sections share one read.
  final _reads = <String, Future<Object?>>{};

  Future<T> shared<T>(String key, Future<T> Function() task) async =>
      (await _reads.putIfAbsent(key, () => schedule<T>(task))) as T;

  void stop(Object error, StackTrace stackTrace) {
    if (_stopped) return;
    _failure = error;
    _failureStack = stackTrace;
    _stopped = true;
    while (_waiters.isNotEmpty) {
      _waiters.removeFirst().complete(false);
    }
  }

  Future<T> schedule<T>(Future<T> Function() task) async {
    if (!await _acquire()) {
      Error.throwWithStackTrace(_failure!, _failureStack!);
    }
    try {
      _stopIfInactive();
      if (_stopped) Error.throwWithStackTrace(_failure!, _failureStack!);
      return await task();
    } on Object catch (error, stackTrace) {
      // Stop before releasing the slot: a freed slot must never be handed to
      // a still-queued read once this read's failure is already fatal.
      if (!HomeReadSession.isTransient(error)) stop(error, stackTrace);
      rethrow;
    } finally {
      _release();
    }
  }

  Future<bool> _acquire() {
    _stopIfInactive();
    if (_stopped) return Future.value(false);
    if (_active < _maxConcurrent) {
      _active++;
      return Future.value(true);
    }
    final completer = Completer<bool>();
    _waiters.add(completer);
    return completer.future;
  }

  void _stopIfInactive() {
    if (!_stopped && _isActive?.call() == false) {
      // Reads already in flight may settle; don't start queued work for a
      // disposed or superseded Home. No extra request is made on initial load.
      stop(StateError('Home catalog read cancelled.'), StackTrace.current);
    }
  }

  void _release() {
    _active--;
    if (_waiters.isEmpty) return;
    if (_stopped) {
      while (_waiters.isNotEmpty) {
        _waiters.removeFirst().complete(false);
      }
      return;
    }
    _active++;
    _waiters.removeFirst().complete(true);
  }
}

HomeProductItem homeProductFromCatalog(CatalogProduct product) {
  final money = product.prices;
  final regular = BigInt.tryParse(money.regularPriceMinor);
  final price = BigInt.tryParse(money.priceMinor);
  final discount =
      regular != null &&
          price != null &&
          regular > BigInt.zero &&
          price >= BigInt.zero &&
          price < regular
      ? (((regular - price) * BigInt.from(100)) ~/ regular).toInt()
      : 0;
  // Exact string minor→decimal conversion. Missing images remain missing so
  // the existing network-image placeholder renders the real item; never drop
  // it or fabricate a merchandise image/product.
  return HomeProductItem(
    id: product.id,
    name: product.name,
    imageUrl: product.primaryImage?.cardSource.toString() ?? '',
    compactCoverUrl: product.primaryImage?.compactVariant?.toString(),
    imageUrls: List<String>.unmodifiable(
      product.images.map((image) => image.cardSource.toString()),
    ),
    price: money.decimalAmount(money.priceMinor),
    regularPrice: money.regularPriceMinor.isEmpty
        ? null
        : money.decimalAmount(money.regularPriceMinor),
    currencyCode: money.currencyCode,
    currencySymbol: money.currencySymbol,
    inStock: product.isInStock,
    badge: null,
    rating: product.averageRating,
    reviewCount: product.reviewCount,
    discountPercent: discount,
    action: HomeAction(type: 'product', value: '${product.id}'),
  );
}

CategoryGridBlock _categories(
  CategoryGridBlock b,
  List<CatalogCategory> items,
) => CategoryGridBlock(
  id: b.id,
  enabled: b.enabled,
  presentation: b.presentation,
  title: b.title,
  subtitle: b.subtitle,
  items: List<CategoryItem>.unmodifiable(
    items.map(
      (c) => CategoryItem(
        id: c.id,
        name: c.name,
        imageUrl: c.image?.source.toString() ?? '',
        action: HomeAction(type: 'category', value: '${c.id}'),
      ),
    ),
  ),
  columns: b.columns,
  showNames: b.showNames,
  layout: b.layout,
  itemsAlignment: b.itemsAlignment,
  imageShape: b.imageShape,
  imageSize: b.imageSize,
  gap: b.gap,
  rowGap: b.rowGap,
  labelSize: b.labelSize,
  labelColor: b.labelColor,
);

ProductCarouselBlock _carousel(
  ProductCarouselBlock b,
  List<HomeProductItem> items,
) => ProductCarouselBlock(
  id: b.id,
  enabled: b.enabled,
  presentation: b.presentation,
  title: b.title,
  subtitle: b.subtitle,
  items: items,
  showViewAll: b.showViewAll,
  viewAllLabel: b.viewAllLabel,
  viewAllAction: b.viewAllAction,
  cardStyle: b.cardStyle,
  cardOutlineColor: b.cardOutlineColor,
  cardOutlineWidth: b.cardOutlineWidth,
  itemWidth: b.itemWidth,
  imageRatio: b.imageRatio,
  cardRadius: b.cardRadius,
  showName: b.showName,
  showPrice: b.showPrice,
  showRegularPrice: b.showRegularPrice,
  showBadge: b.showBadge,
  showRating: b.showRating,
  quickAddEnabled: b.quickAddEnabled,
  contentBottomPadding: b.contentBottomPadding,
  imageSwipeEnabled: b.imageSwipeEnabled,
  quickAddAppearance: b.quickAddAppearance,
  wishlistAppearance: b.wishlistAppearance,
);

ProductGridBlock _grid(
  ProductGridBlock b,
  List<HomeProductItem> items,
  Map<String, dynamic> query,
  HomeProductSeedPage? seedPage,
) => ProductGridBlock(
  id: b.id,
  loadAll: b.loadAll,
  catalogSettings: b.catalogSettings,
  seedPage: seedPage,
  productLimit: b.productLimit,
  catalogQuery: Map<String, dynamic>.unmodifiable(query),
  layout: b.layout,
  itemWidth: b.itemWidth,
  // The normalized bundle carries selection only in catalog_query.
  // Keep that same selection when the All feed requests later pages.
  source: switch (query['mode']) {
    'ids' => 'manual',
    'all' => 'latest',
    final String mode => mode,
    _ => b.source,
  },
  categoryId: query['category_id'] as int? ?? 0,
  productIds: (query['ids'] as List?)?.cast<int>() ?? const [],
  enabled: b.enabled,
  presentation: b.presentation,
  title: b.title,
  subtitle: b.subtitle,
  items: items,
  columns: b.columns,
  showViewAll: b.showViewAll,
  viewAllLabel: b.viewAllLabel,
  viewAllAction: b.viewAllAction,
  viewAllPosition: b.viewAllPosition,
  viewAllAlignment: b.viewAllAlignment,
  viewAllStyle: b.viewAllStyle,
  viewAllShape: b.viewAllShape,
  cardStyle: b.cardStyle,
  cardOutlineColor: b.cardOutlineColor,
  cardOutlineWidth: b.cardOutlineWidth,
  imageRatio: b.imageRatio,
  cardRadius: b.cardRadius,
  showName: b.showName,
  showPrice: b.showPrice,
  showRegularPrice: b.showRegularPrice,
  showBadge: b.showBadge,
  showRating: b.showRating,
  quickAddEnabled: b.quickAddEnabled,
  contentBottomPadding: b.contentBottomPadding,
  imageSwipeEnabled: b.imageSwipeEnabled,
  quickAddAppearance: b.quickAddAppearance,
  wishlistAppearance: b.wishlistAppearance,
);

FormatException _unsupported() => const FormatException(
  'Unsupported APP_DESIGN_BUNDLE catalog selector; no filter is silently ignored.',
);
