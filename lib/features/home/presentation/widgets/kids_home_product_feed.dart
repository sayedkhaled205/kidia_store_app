import 'package:mobishop_store_app/features/catalog/data/repositories/shopify_catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'dart:convert';
import 'dart:math' as math;
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_pagination_footer.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/core/app_design/app_design_hydration58.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'home_product_loading_placeholder.dart';
import 'home_block_widgets.dart';

/// Product data adapter for Home. Rendering and pagination controls are shared
/// with Catalog; the initial Home packet remains visible until a page succeeds.
class KidsHomeProductFeed extends ConsumerStatefulWidget {
  const KidsHomeProductFeed({
    required this.block,
    required this.scrollController,
    required this.onAction,
    super.key,
  });

  final ProductGridBlock block;
  final ScrollController scrollController;
  final ValueChanged<HomeAction> onAction;

  @override
  ConsumerState<KidsHomeProductFeed> createState() =>
      _KidsHomeProductFeedState();
}

class _KidsHomeProductFeedState extends ConsumerState<KidsHomeProductFeed>
    with AutomaticKeepAliveClientMixin<KidsHomeProductFeed> {
  List<HomeProductItem> _items = const [];
  int _page = 0;
  int _generation = 0;
  bool _loading = false;
  bool _hasMore = true;
  bool _failed = false;
  String? _locale;
  int? _totalPages;
  int _requestedPage = 1;
  final _shopifyAnchors = <int, String>{};
  final _manualItems = <int, HomeProductItem>{};
  double? _lastPixels;
  int? _edgePointer;
  Offset? _edgeStart;
  final _productBounds = GlobalKey();
  static const _minimumPrefetch = 160.0;
  static const _maximumPrefetch = 1040.0;

  @override
  bool get wantKeepAlive => _page > 1;

  CatalogRepository get _catalog => ref.read(catalogRepositoryProvider);
  CmsPageComponent? get _settings => widget.block.catalogSettings == null
      ? null
      : CmsPageComponent(
          id: widget.block.id,
          type: 'product_grid',
          enabled: true,
          settings: widget.block.catalogSettings!,
        );
  String get _mode =>
      _settings?.string('pagination_mode', 'load_more') ?? 'automatic';
  bool get _automatic =>
      _mode == 'automatic' || (_mode == 'none' && widget.block.loadAll);
  int get _pageSize => homeProductBatchSize58(
    widget.block,
    _catalog,
    fallback: widget.block.seedPage?.page.perPage ?? 20,
  );

  bool get _carousel => widget.block.layout == 'carousel';
  final _rowController = ScrollController();
  ScrollController get _activeController =>
      _carousel ? _rowController : widget.scrollController;

  CatalogProductQuery _queryFor(int page) {
    final block = widget.block;
    return homeProductQuery58(
      {
        if (block.catalogQuery.isEmpty) 'sort': 'newest',
        ...block.catalogQuery,
        'mode': block.catalogQuery['mode'] ?? block.source,
        if (block.source == 'category') 'category_id': block.categoryId,
        if (block.source == 'search')
          'search': block.catalogQuery['search'] ?? '',
      },
      page: page,
      perPage: _pageSize,
    );
  }

  bool _matchesSeed(HomeProductSeedPage seed) {
    if (!identical(seed.catalog, _catalog) ||
        seed.page.page != 1 ||
        seed.page.perPage != _pageSize) {
      return false;
    }
    if (widget.block.source == 'manual') return seed.query == null;
    final query = seed.query;
    return query != null &&
        jsonEncode(query.toStoreApiQuery()) ==
            jsonEncode(_queryFor(1).toStoreApiQuery());
  }

  void _initializePage() {
    final seed = widget.block.seedPage;
    if (seed != null && _matchesSeed(seed)) {
      _acceptPage(seed.page, 1);
      return;
    }
    // A CMS/legacy payload can still paint immediately. Establish a real
    // page-1 session only when the customer actually asks for more.
    _items = widget.block.items.take(_pageSize).toList(growable: false);
    if (_items.isNotEmpty) return;
    final generation = _generation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && generation == _generation) _loadPage(1);
    });
  }

  void _reset() {
    _generation++;
    _page = 0;
    _shopifyAnchors.clear();
    _manualItems.clear();
    _totalPages = null;
    _requestedPage = 1;
    _loading = false;
    _hasMore = true;
    _failed = false;
    _initializePage();
    updateKeepAlive();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context).toLanguageTag();
    if (_locale != null && _locale != locale) _reset();
    _locale = locale;
  }

  @override
  void initState() {
    super.initState();
    _initializePage();
    _attachScrollListener();
  }

  @override
  void didUpdateWidget(covariant KidsHomeProductFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController ||
        oldWidget.block.layout != widget.block.layout) {
      (oldWidget.block.layout == 'carousel'
              ? _rowController
              : oldWidget.scrollController)
          .removeListener(_onScroll);
      _attachScrollListener();
    }
    if (identical(oldWidget.block, widget.block)) return;
    // Preserve pages already loaded when product details refresh in place.
    // A different result order or filter establishes a new paging sequence.
    if (oldWidget.block.items.map((p) => p.id).join(',') !=
            widget.block.items.map((p) => p.id).join(',') ||
        oldWidget.block.source != widget.block.source ||
        oldWidget.block.categoryId != widget.block.categoryId ||
        oldWidget.block.productIds.join(',') !=
            widget.block.productIds.join(',') ||
        oldWidget.block.loadAll != widget.block.loadAll ||
        oldWidget.block.seedPage?.page.nextCursor !=
            widget.block.seedPage?.page.nextCursor ||
        oldWidget.block.productLimit != widget.block.productLimit ||
        jsonEncode(oldWidget.block.catalogSettings) !=
            jsonEncode(widget.block.catalogSettings) ||
        jsonEncode(oldWidget.block.catalogQuery) !=
            jsonEncode(widget.block.catalogQuery)) {
      _reset();
    } else if (!identical(oldWidget.block.items, widget.block.items)) {
      // Refresh product details without discarding pages the customer loaded.
      final fresh = {for (final item in widget.block.items) item.id: item};
      _items = [for (final item in _items) fresh[item.id] ?? item];
      if (widget.block.source == 'manual') _manualItems.addAll(fresh);
    }
  }

  @override
  void dispose() {
    _generation++;
    _activeController.removeListener(_onScroll);
    _rowController.dispose();
    super.dispose();
  }

  void _attachScrollListener() {
    final controller = _activeController;
    _lastPixels = controller.hasClients ? controller.position.pixels : null;
    controller.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          identical(controller, _activeController) &&
          controller.hasClients) {
        _lastPixels ??= controller.position.pixels;
      }
    });
  }

  bool _nearSectionEnd(ScrollPosition position) {
    if (!position.hasContentDimensions) return false;
    // Give the next page one and a half screens to arrive, only for the row
    // being swiped or a vertical section already in view. Nothing chains
    // another automatic request merely because this response completes.
    final lead = (position.viewportDimension * 1.5).clamp(
      _minimumPrefetch,
      _maximumPrefetch,
    );
    if (_carousel) return position.extentAfter <= lead;
    final box = _productBounds.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final Object? viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport is! RenderBox || !viewport.hasSize) return false;
    final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
    final bottom = top + box.size.height;
    return top < viewport.size.height &&
        bottom >= 0 &&
        bottom <= viewport.size.height + lead;
  }

  void _onScroll() {
    if (!_activeController.hasClients) return;
    final position = _activeController.position;
    final previous = _lastPixels;
    _lastPixels = position.pixels;
    // Content/restore adjustments during layout are not a forward swipe.
    if (previous != null &&
        position.pixels > previous &&
        SchedulerBinding.instance.schedulerPhase !=
            SchedulerPhase.persistentCallbacks) {
      _requestAtEnd();
    }
  }

  void _requestAtEnd() {
    if (!mounted ||
        !_automatic ||
        _loading ||
        _failed ||
        !_hasMore ||
        !_activeController.hasClients ||
        !_nearSectionEnd(_activeController.position)) {
      return;
    }
    _loadMore();
  }

  // A short page may not move the scroll position at all, especially a
  // carousel that fits on screen. A forward gesture at its edge is still
  // a request for more, without enabling blank scrolling or a new button.
  void _startEdgeGesture(PointerDownEvent event) {
    if (!_automatic ||
        !_activeController.hasClients ||
        _activeController.position.extentAfter > .5) {
      return;
    }
    _edgePointer = event.pointer;
    _edgeStart = event.position;
  }

  void _finishEdgeGesture(PointerEvent event) {
    if (event.pointer == _edgePointer) {
      _edgePointer = null;
      _edgeStart = null;
    }
  }

  void _moveEdgeGesture(PointerMoveEvent event) {
    final start = _edgeStart;
    if (start == null || event.pointer != _edgePointer) return;
    final delta = event.position - start;
    final forward = !_carousel
        ? -delta.dy
        : Directionality.of(context) == TextDirection.rtl
        ? delta.dx
        : -delta.dx;
    final cross = _carousel ? delta.dy : delta.dx;
    if (forward > 15 && forward > cross.abs()) {
      _finishEdgeGesture(event);
      _requestAtEnd();
    }
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        !_activeController.hasClients ||
        _activeController.position.extentAfter > .5) {
      return;
    }
    final horizontal = Directionality.of(context) == TextDirection.rtl
        ? -event.scrollDelta.dx
        : event.scrollDelta.dx;
    final forward = _carousel ? horizontal : event.scrollDelta.dy;
    if (forward > 0) _requestAtEnd();
  }

  Future<void> _loadMore() async {
    if (!_hasMore || _loading) return;
    await _pageRequested(_page == 0 && _items.isNotEmpty ? 2 : _page + 1);
  }

  Future<void> _pageRequested(int target) async {
    if (_loading || target < 1) return;
    if (_page == 0 && target == 2) {
      final generation = _generation;
      await _loadPage(1);
      // At most one continuation for this explicit scroll/button intent.
      // Without it, an unchanged seed could leave the user stuck at the edge.
      if (!mounted ||
          generation != _generation ||
          _page != 1 ||
          !_hasMore ||
          _failed) {
        return;
      }
    }
    await _loadPage(target);
  }

  Future<void> _loadPage(int target) async {
    if (_loading ||
        target < 1 ||
        (_totalPages != null && target > _totalPages!)) {
      return;
    }
    _requestedPage = target;
    final generation = _generation;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      if (!const {
        'latest',
        'featured',
        'on_sale',
        'best_selling',
        'top_rated',
        'category',
        'brand',
        'manual',
        'search',
      }.contains(widget.block.source)) {
        throw const FormatException('This product source cannot be paginated.');
      }
      if (widget.block.source == 'brand') {
        validateCatalogQuery58(widget.block.catalogQuery, categories: false);
        if (widget.block.catalogQuery['mode'] != 'brand') {
          throw const FormatException(
            'The product brand selection is incomplete.',
          );
        }
      }
      if (_settings != null &&
          ((widget.block.source == 'category' &&
                  widget.block.categoryId <= 0) ||
              (widget.block.source == 'manual' &&
                  widget.block.productIds.isEmpty) ||
              (widget.block.source == 'search' &&
                  '${widget.block.catalogQuery['search'] ?? ''}'
                      .trim()
                      .isEmpty))) {
        throw const FormatException('The product selection is incomplete.');
      }
      final repository = ref.read(catalogRepositoryProvider);
      final CatalogPage<HomeProductItem> page;
      if (widget.block.source == 'manual') {
        page = await _manualPage(target, repository, generation);
      } else {
        final query = _queryFor(target);
        final result = await (repository is ShopifyCatalogRepository
            ? repository.getHomeProducts(query, after: _shopifyAnchors[target])
            : repository.getProducts(query));
        if (widget.block.source == 'brand') {
          validateHomeBrandProducts58(result.items, widget.block.catalogQuery);
        }
        page = result.map(homeProductFromCatalog);
      }
      if (!mounted || generation != _generation) return;
      setState(() {
        _acceptPage(page, target);
        _loading = false;
      });
      updateKeepAlive();
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _acceptPage(CatalogPage<HomeProductItem> page, int target) {
    if (_catalog is ShopifyCatalogRepository &&
        widget.block.source != 'manual') {
      final next = page.nextCursor;
      if (next != null &&
          _shopifyAnchors.entries.any(
            (entry) => entry.key <= target && entry.value == next,
          )) {
        throw const FormatException('Shopify catalog cursor did not advance.');
      }
      if (next == null || _shopifyAnchors[target + 1] != next) {
        _shopifyAnchors.removeWhere((number, _) => number > target);
      }
      if (next != null) _shopifyAnchors[target + 1] = next;
    }
    final cap = widget.block.productLimit;
    final remaining = cap == null
        ? page.items.length
        : math.max(0, cap - (target - 1) * _pageSize);
    final unique = <int, HomeProductItem>{
      if (_page > 0 && _mode != 'numbers' && target > 1)
        for (final item in _items) item.id: item,
      for (final product in page.items.take(remaining)) product.id: product,
    };
    _items = unique.values.toList(growable: false);
    if (widget.block.source == 'manual') _manualItems.addAll(unique);
    _page = page.page;
    _totalPages = page.totalPages == null || cap == null
        ? page.totalPages
        : math.min(page.totalPages!, (cap / _pageSize).ceil());
    _hasMore = page.hasNextPage && (cap == null || target * _pageSize < cap);
  }

  Future<CatalogPage<HomeProductItem>> _manualPage(
    int target,
    CatalogRepository repository,
    int generation,
  ) async {
    final allIds = widget.block.productIds
        .where((id) => id > 0)
        .toSet()
        .toList();
    final cap = math.min(
      allIds.length,
      widget.block.productLimit ?? allIds.length,
    );
    final ids = allIds
        .take(cap)
        .skip((target - 1) * _pageSize)
        .take(_pageSize)
        .toList();
    // Reuse existing details and load only the requested part of the saved IDs.
    final known = <int, HomeProductItem>{
      ..._manualItems,
      for (final item in widget.block.items) item.id: item,
      for (final item in _items) item.id: item,
    };
    final result = <HomeProductItem>[];
    for (var start = 0; start < ids.length; start += 3) {
      if (!mounted || generation != _generation) {
        throw StateError('Stale page.');
      }
      final batch = ids.skip(start).take(3);
      result.addAll(
        await Future.wait(
          batch.map((id) async {
            if (known.containsKey(id)) return known[id]!;
            final product = await repository.getProduct(id);
            if (product.id != id) {
              throw const FormatException('Unexpected selected product.');
            }
            return homeProductFromCatalog(product);
          }),
        ),
      );
    }
    return CatalogPage<HomeProductItem>(
      items: result,
      page: target,
      perPage: _pageSize,
      totalItems: cap,
      totalPages: (cap / _pageSize).ceil(),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final b = widget.block;
    final block = ProductGridBlock(
      id: b.id,
      enabled: b.enabled,
      presentation: b.presentation,
      title: b.title,
      subtitle: b.subtitle,
      items: _items,
      loadAll: b.loadAll,
      catalogSettings: b.catalogSettings,
      productLimit: b.productLimit,
      catalogQuery: b.catalogQuery,
      source: b.source,
      categoryId: b.categoryId,
      productIds: b.productIds,
      columns: b.columns,
      layout: b.layout,
      itemWidth: b.itemWidth,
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
    final waitingForFirstItems = _page == 0 && _items.isEmpty && !_failed;
    return Column(
      children: [
        if (waitingForFirstItems)
          HomeProductLoadingPlaceholder(block: b)
        else
          Listener(
            onPointerDown: _startEdgeGesture,
            onPointerMove: _moveEdgeGesture,
            onPointerUp: _finishEdgeGesture,
            onPointerCancel: _finishEdgeGesture,
            onPointerSignal: _onPointerSignal,
            child: ProductGridBlockWidget(
              key: _productBounds,
              block: block,
              onAction: widget.onAction,
              horizontalScrollController: _rowController,
              trailingItem: _automatic && _loading && _items.isNotEmpty
                  ? HomeProductLoadingPlaceholder.nextCard(block: block)
                  : null,
            ),
          ),
        if (_settings != null &&
            !waitingForFirstItems &&
            (_mode != 'none' || _failed))
          CatalogPaginationFooter(
            settings: _settings!,
            showLoadingStatus: false,
            state: CatalogProductListState(
              search: '',
              page: math.max(1, _page),
              totalPages: _totalPages,
              cursorPagination: _totalPages == null,
              cursorHasNextPage: _hasMore,
              cursorHasPreviousPage: _page > 1,
              isLoadingMore: _loading,
              loadMoreError: _failed ? true : null,
            ),
            onRetry: () => _loadPage(_requestedPage),
            onLoadMore: _loadMore,
            onLoadPage: _pageRequested,
          ),
        if (_settings == null && _failed)
          TextButton.icon(
            onPressed: _loadMore,
            icon: const Icon(Icons.refresh),
            label: Text(
              Localizations.localeOf(context).languageCode == 'ar'
                  ? 'تعذر تحميل المزيد · إعادة المحاولة'
                  : 'Could not load more · Retry',
            ),
          ),
      ],
    );
  }
}
