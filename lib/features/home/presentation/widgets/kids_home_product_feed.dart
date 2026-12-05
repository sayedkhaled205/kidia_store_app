import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'dart:convert';
import 'dart:math' as math;
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_pagination_footer.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/core/app_design/app_design_hydration58.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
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

class _KidsHomeProductFeedState extends ConsumerState<KidsHomeProductFeed> {
  List<HomeProductItem> _items = const [];
  int _page = 0;
  int _generation = 0;
  bool _loading = false;
  bool _hasMore = true;
  bool _failed = false;
  String? _locale;
  int? _totalPages;
  int _requestedPage = 1;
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
  int get _pageSize {
    final size = (_settings?.number('products_per_page', 20) ?? 20)
        .round()
        .clamp(1, 100);
    return _settings == null || widget.block.productLimit == null
        ? size
        : math.min(size, widget.block.productLimit!);
  }

  List<HomeProductItem> get _seed => _settings == null
      ? widget.block.items
      : widget.block.items.take(_pageSize).toList(growable: false);
  void _scheduleFirstPage() {
    final generation = _generation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _generation) return;
      if (_settings != null) {
        // The seed has no cursor-session identity. Establish page 1 at this
        // exact page size before asking a cursor-backed repository for page 2.
        _loadPage(1);
      } else {
        _onScroll();
      }
    });
  }

  final _rowController = ScrollController();
  ScrollController get _activeController => widget.block.layout == 'carousel'
      ? _rowController
      : widget.scrollController;

  void _reset() {
    _generation++;
    _items = _seed;
    _page = 0;
    _totalPages = null;
    _requestedPage = 1;
    _loading = false;
    _hasMore = true;
    _failed = false;
    _scheduleFirstPage();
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
    _items = _seed;
    _activeController.addListener(_onScroll);
    _scheduleFirstPage();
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
      _activeController.addListener(_onScroll);
      WidgetsBinding.instance.addPostFrameCallback((_) => _onScroll());
    }
    // Home refreshes every 15 seconds. Preserve appended pages when the seed
    // is unchanged, but reset when its product order or locale changes.
    if (oldWidget.block.items.map((p) => p.id).join(',') !=
            widget.block.items.map((p) => p.id).join(',') ||
        oldWidget.block.source != widget.block.source ||
        oldWidget.block.categoryId != widget.block.categoryId ||
        oldWidget.block.productIds.join(',') !=
            widget.block.productIds.join(',') ||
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
    }
  }

  @override
  void dispose() {
    _generation++;
    _activeController.removeListener(_onScroll);
    _rowController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!mounted ||
        _loading ||
        _mode != 'automatic' ||
        _failed ||
        !_hasMore ||
        !_activeController.hasClients) {
      return;
    }
    if (_activeController.position.extentAfter < 600) _loadMore();
  }

  Future<void> _loadMore() async {
    if (!_hasMore) return;
    await _loadPage(_page + 1);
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
        final result = await repository.getProducts(
          CatalogProductQuery(
            page: target,
            perPage: _pageSize,
            search: widget.block.source == 'search'
                ? '${widget.block.catalogQuery['search'] ?? ''}'
                : '',
            sort: homeCatalogSort58({
              if (widget.block.catalogQuery.isEmpty) 'sort': 'newest',
              ...widget.block.catalogQuery,
              'mode': widget.block.catalogQuery['mode'] ?? widget.block.source,
            }),
            categoryIds: widget.block.source == 'category'
                ? [widget.block.categoryId]
                : const [],
            brandIds: widget.block.source == 'brand'
                ? [widget.block.catalogQuery['brand_id'] as int]
                : const [],
            featured: widget.block.source == 'featured' ? true : null,
            onSale: widget.block.source == 'on_sale' ? true : null,
          ),
        );
        if (widget.block.source == 'brand') {
          validateHomeBrandProducts58(result.items, widget.block.catalogQuery);
        }
        page = result.map(homeProductFromCatalog);
      }
      if (!mounted || generation != _generation) return;
      final cap = _settings == null ? null : widget.block.productLimit;
      final remaining = cap == null
          ? page.items.length
          : math.max(0, cap - (target - 1) * _pageSize);
      final unique = <int, HomeProductItem>{
        if (_page > 0 && _mode != 'numbers' && target > 1)
          for (final item in _items) item.id: item,
        for (final product in page.items.take(remaining)) product.id: product,
      };
      setState(() {
        _items = unique.values.toList(growable: false);
        _page = page.page;
        _totalPages = page.totalPages == null
            ? null
            : cap == null
            ? page.totalPages
            : math.min(page.totalPages!, (cap / _pageSize).ceil());
        _hasMore =
            page.hasNextPage && (cap == null || target * _pageSize < cap);
        _loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _onScroll());
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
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
    final cap = _settings == null
        ? allIds.length
        : math.min(allIds.length, widget.block.productLimit ?? allIds.length);
    final ids = allIds
        .take(cap)
        .skip((target - 1) * _pageSize)
        .take(_pageSize)
        .toList();
    // Manual selections already have complete detail records after hydration.
    // Reuse any of those records, including products beyond the visible page.
    final known = <int, HomeProductItem>{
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
    return Column(
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (notification) {
            if (b.layout == 'carousel' &&
                notification.depth == 0 &&
                notification.metrics.axis == Axis.horizontal) {
              WidgetsBinding.instance.addPostFrameCallback((_) => _onScroll());
            }
            return false;
          },
          child: ProductGridBlockWidget(
            block: block,
            onAction: widget.onAction,
            horizontalScrollController: _rowController,
          ),
        ),
        if (_settings != null && (_mode != 'none' || _loading || _failed))
          CatalogPaginationFooter(
            settings: _settings!,
            state: CatalogProductListState(
              search: '',
              page: _page,
              totalPages: _totalPages,
              cursorPagination: _totalPages == null,
              cursorHasNextPage: _hasMore,
              cursorHasPreviousPage: _page > 1,
              isLoadingMore: _loading,
              loadMoreError: _failed ? true : null,
            ),
            onRetry: () => _loadPage(_requestedPage),
            onLoadMore: _loadMore,
            onLoadPage: _loadPage,
          ),
        if (_settings == null && _loading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: CircularProgressIndicator(),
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
