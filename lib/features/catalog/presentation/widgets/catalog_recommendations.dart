import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_change_source.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/catalog_copy.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_footer_label.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/shared/widgets/product/shared_product_card_provider.dart';
import 'package:mobishop_store_app/shared/widgets/product/catalog_photo_viewport.dart';

/// One responsive recommendation section for Wishlist and Product details.
class CatalogRecommendations extends ConsumerStatefulWidget {
  const CatalogRecommendations({
    super.key,
    required this.repository,
    required this.settings,
    required this.horizontalPadding,
    required this.cardBuilder,
    this.relatedTo,
    this.onMore,
  });

  final CatalogRepository repository;
  final CmsPageComponent settings;
  final double horizontalPadding;
  final Widget Function(CatalogProduct product, bool fitImageRatio) cardBuilder;
  final CatalogProduct? relatedTo;
  final VoidCallback? onMore;

  @override
  ConsumerState<CatalogRecommendations> createState() =>
      _CatalogRecommendationsState();
}

class _CatalogRecommendationsState
    extends ConsumerState<CatalogRecommendations> {
  static const int _maximumPageSize = 12;
  StreamSubscription<int>? _catalogSubscription;
  Future<CatalogPage<CatalogProduct>>? _firstPage;
  final List<CatalogProduct> _additionalProducts = [];
  CatalogPage<CatalogProduct>? _lastPage;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  bool _paginationStalled = false;

  static int? _limitFor(CmsPageComponent settings) {
    if (settings.string('limit', '').toLowerCase() == 'all') return null;
    final double value = settings.number('limit', _maximumPageSize.toDouble());
    final int limit = value.isFinite ? value.round() : _maximumPageSize;
    return limit > 0 ? limit : _maximumPageSize;
  }

  int get _pageSize {
    final int? limit = _limitFor(widget.settings);
    return limit == null || limit > _maximumPageSize ? _maximumPageSize : limit;
  }

  @override
  void initState() {
    super.initState();
    _listenForChanges();
    _restart();
  }

  void _listenForChanges() {
    _catalogSubscription?.cancel();
    final source = widget.repository;
    if (source is CatalogChangeSource) {
      _catalogSubscription = (source as CatalogChangeSource).catalogChanges
          .listen((_) {
            if (mounted && widget.settings.enabled) setState(_restart);
          });
    }
  }

  @override
  void dispose() {
    _catalogSubscription?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(CatalogRecommendations oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changedRepository = !identical(
      oldWidget.repository,
      widget.repository,
    );
    if (changedRepository) _listenForChanges();
    if (changedRepository ||
        oldWidget.relatedTo?.id != widget.relatedTo?.id ||
        oldWidget.settings.enabled != widget.settings.enabled ||
        oldWidget.settings.string('source', '') !=
            widget.settings.string('source', '') ||
        _limitFor(oldWidget.settings) != _limitFor(widget.settings)) {
      _restart();
    }
  }

  Future<CatalogPage<CatalogProduct>> _loadPage(int page) async => widget
      .repository
      .getProducts(
        CatalogProductQuery(
          page: page,
          perPage: _pageSize,
          sort: CatalogSort.popularity,
          categoryIds:
              widget.relatedTo?.categories.map((category) => category.id) ??
              const <int>[],
          excludeIds: [if (widget.relatedTo case final product?) product.id],
        ),
      )
      .timeout(const Duration(seconds: 8));

  void _restart() {
    _additionalProducts.clear();
    _lastPage = null;
    _loadingMore = false;
    _loadMoreFailed = false;
    _paginationStalled = false;
    if (!widget.settings.enabled) {
      _firstPage = null;
      return;
    }
    final primary = _loadPage(1);
    _firstPage = primary;
    final current = widget.relatedTo;
    // Only the default category feed can broaden its results. Wishlist
    // already requests popular items, and explicit sources keep their scope.
    if (current != null &&
        current.categories.any((category) => category.id > 0) &&
        widget.settings.string('source', '').trim().isEmpty) {
      unawaited(_fillSparseCategory(primary, current.id));
    }
  }

  Future<void> _fillSparseCategory(
    Future<CatalogPage<CatalogProduct>> primary,
    int currentId,
  ) async {
    // FutureBuilder renders the primary page immediately, independently
    // of this single optional request. Never replace it with a fill error.
    try {
      final first = await primary;
      if (!mounted || !identical(primary, _firstPage) || first.hasNextPage) {
        return;
      }
      final seen = <int>{currentId, for (final item in first.items) item.id};
      final remaining = _pageSize - (seen.length - 1);
      if (remaining <= 0) return;
      final popular = await widget.repository
          .getProducts(
            CatalogProductQuery(
              perPage: _pageSize,
              sort: CatalogSort.popularity,
              excludeIds: seen,
            ),
          )
          .timeout(const Duration(seconds: 8));
      if (!mounted || !identical(primary, _firstPage)) return;
      final extra = popular.items
          .where((item) => seen.add(item.id))
          .take(remaining)
          .toList();
      if (extra.isNotEmpty) setState(() => _additionalProducts.addAll(extra));
    } catch (_) {
      // Primary failures retain the section retry action. A failed fill
      // leaves the existing category matches available to the shopper.
    }
  }

  void _retry() => setState(_restart);

  Future<void> _loadMore(
    CatalogPage<CatalogProduct> currentPage,
    List<CatalogProduct> displayedProducts,
  ) async {
    if (_loadingMore) return;
    final firstPage = _firstPage;
    final int? limit = _limitFor(widget.settings);
    setState(() {
      _loadingMore = true;
      _loadMoreFailed = false;
    });

    try {
      final nextPage = await _loadPage(currentPage.page + 1);
      if (!mounted || !identical(firstPage, _firstPage)) return;
      final seen = displayedProducts.map((product) => product.id).toSet();
      final nextProducts = nextPage.items.where(
        (product) => product.id != widget.relatedTo?.id && seen.add(product.id),
      );
      setState(() {
        _loadingMore = false;
        if (nextPage.page <= currentPage.page) {
          _paginationStalled = true;
          return;
        }
        _lastPage = nextPage;
        _additionalProducts.addAll(
          limit == null
              ? nextProducts
              : nextProducts.take(limit - displayedProducts.length),
        );
      });
    } catch (_) {
      if (!mounted || !identical(firstPage, _firstPage)) return;
      setState(() {
        _loadingMore = false;
        _loadMoreFailed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.settings.enabled) return const SizedBox.shrink();
    final double padding = widget.horizontalPadding;
    final sideInset = widget.settings
        .number('outer_horizontal_padding', 0)
        .clamp(0, 40)
        .toDouble();
    final publicWishlist =
        widget.relatedTo == null &&
        widget.settings.type == 'sign_in_recommendations';
    final shared =
        !publicWishlist && ref.watch(sharedProductCardProvider) != null;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          cmsFooterLabel(
            widget.settings.string('title', ''),
            Localizations.localeOf(context).languageCode == 'ar'
                ? 'قد يعجبك أيضًا'
                : 'You may also like',
            const ['You may also like', 'قد يعجبك أيضًا'],
          ),
          style: TextStyle(
            fontSize: widget.settings
                .number('title_size', 18)
                .clamp(14, 36)
                .toDouble(),
            fontWeight: cmsTextWeight(
              widget.settings.string('title_weight', '700'),
            ),
            height: 1.2,
          ),
        ),
        SizedBox(
          height: widget.settings
              .number('title_bottom_spacing', 18)
              .clamp(0, 48)
              .toDouble(),
        ),
      ],
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(padding, 14, padding, 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (widget.relatedTo != null)
            InkWell(
              key: const Key('related-products-button'),
              onTap: widget.onMore,
              child: header,
            )
          else
            header,
          FutureBuilder<CatalogPage<CatalogProduct>>(
            future: _firstPage,
            builder: (context, snapshot) {
              final copy = CatalogCopy.of(context);
              if (snapshot.connectionState == ConnectionState.waiting) {
                // A tap before data arrives is clamped to the old scroll
                // extent. Reserve a viewport so the heading can already
                // sit beneath the pinned product tabs on that first tap.
                return SizedBox(
                  height: widget.relatedTo == null
                      ? 160
                      : MediaQuery.sizeOf(context).height,
                  child: const Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return SizedBox(
                  height: 92,
                  child: Center(
                    child: TextButton.icon(
                      key: widget.relatedTo == null
                          ? null
                          : const Key('related-products-retry'),
                      onPressed: _retry,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(copy.retry),
                    ),
                  ),
                );
              }
              final firstPage = snapshot.data;
              if (firstPage == null) return const SizedBox.shrink();
              final seen = <int>{};
              final products = [
                ...firstPage.items
                    .where(
                      (product) =>
                          product.id != widget.relatedTo?.id &&
                          seen.add(product.id),
                    )
                    .take(_pageSize),
                ..._additionalProducts,
              ];
              final currentPage = _lastPage ?? firstPage;
              final limit = _limitFor(widget.settings);
              final hasMore =
                  !_paginationStalled &&
                  currentPage.hasNextPage &&
                  (limit == null || products.length < limit);
              if (products.isEmpty && !hasMore) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (products.isNotEmpty)
                    Padding(
                      padding: widget.relatedTo == null
                          ? EdgeInsets.zero
                          : EdgeInsets.fromLTRB(
                              sideInset,
                              widget.settings
                                  .number('top_spacing', 0)
                                  .clamp(0, 48)
                                  .toDouble(),
                              sideInset,
                              0,
                            ),
                      // A cold catalog layout read only serves actual cards.
                      // Keep it off the initial public recommendation request.
                      child: publicWishlist
                          ? Consumer(
                              builder: (_, ref, _) => _buildProducts(
                                products,
                                ref.watch(sharedProductCardProvider) != null,
                              ),
                            )
                          : _buildProducts(products, shared),
                    ),
                  if (hasMore)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Center(
                        child: _loadingMore
                            ? SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  semanticsLabel: copy.loadingMore,
                                ),
                              )
                            : OutlinedButton(
                                key: Key(
                                  widget.relatedTo == null
                                      ? 'wishlist-recommendations-load-more'
                                      : 'related-products-load-more',
                                ),
                                onPressed: () =>
                                    _loadMore(currentPage, products),
                                child: Text(
                                  _loadMoreFailed
                                      ? '${copy.loadMoreFailed} · ${copy.retry}'
                                      : copy.loadMore,
                                ),
                              ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildProducts(List<CatalogProduct> products, bool shared) {
    final String layoutStyle = widget.settings.string('layout_style', 'grid');
    final int columns = widget.settings
        .number('columns', 2)
        .round()
        .clamp(1, widget.relatedTo == null ? 3 : 4)
        .toInt();
    final double gap = widget.settings
        .number('gap', 8)
        .clamp(0, widget.relatedTo == null ? 24 : 32)
        .toDouble();
    Widget gridCard(BuildContext owner, Widget card, int index, int columns) {
      // A tap on Recommend jumps straight to the first two rows. Give at
      // most four covers priority, and leave distant rows off the queue.
      final related = widget.relatedTo != null;
      if (index < columns || (related && index < 4 && index < columns * 2)) {
        return card;
      }
      return CatalogPhotoViewport.belowFirstRow(
        owner,
        card,
        boundedLookahead: related,
      );
    }

    if (shared) {
      Widget card(CatalogProduct product, double width) =>
          SizedBox(width: width, child: widget.cardBuilder(product, true));
      if (layoutStyle == 'carousel') {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var index = 0; index < products.length; index++) ...[
                if (index > 0) SizedBox(width: gap),
                card(products[index], 168),
              ],
            ],
          ),
        );
      }
      return LayoutBuilder(
        builder: (context, constraints) {
          final count = layoutStyle == 'compact'
              ? (columns + 1).clamp(2, 3).toInt()
              : columns;
          final width = (constraints.maxWidth - gap * (count - 1)) / count;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (var i = 0; i < products.length; i++)
                gridCard(context, card(products[i], width), i, count),
            ],
          );
        },
      );
    }
    if (layoutStyle == 'carousel') {
      return SizedBox(
        height: 250,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: products.length,
          separatorBuilder: (_, _) => SizedBox(width: gap),
          itemBuilder: (BuildContext context, int index) => SizedBox(
            width: 168,
            child: widget.cardBuilder(products[index], false),
          ),
        ),
      );
    }
    final crossCount = layoutStyle == 'compact'
        ? (columns + 1).clamp(2, 3).toInt()
        : columns;
    return GridView.builder(
      key: Key(
        widget.relatedTo == null
            ? 'wishlist-recommendations-grid'
            : 'related-products-grid',
      ),
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossCount,
        mainAxisSpacing: gap,
        crossAxisSpacing: gap,
        childAspectRatio:
            widget.settings
                .number('image_ratio', .82)
                .clamp(.6, 1.8)
                .toDouble() *
            (widget.settings.boolean('show_price', true) ? .78 : 1),
      ),
      itemCount: products.length,
      itemBuilder: (_, int index) {
        final CatalogProduct product = products[index];
        final card = widget.cardBuilder(product, false);
        return gridCard(context, card, index, crossCount);
      },
    );
  }
}

FontWeight cmsTextWeight(String value) {
  switch (int.tryParse(value) ?? 700) {
    case 400:
      return FontWeight.w400;
    case 500:
      return FontWeight.w500;
    case 600:
      return FontWeight.w600;
    case 800:
      return FontWeight.w800;
    default:
      return FontWeight.w700;
  }
}
