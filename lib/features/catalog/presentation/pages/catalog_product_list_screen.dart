import 'dart:async';
import 'dart:collection';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_image_model.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/core/network/public_catalog_cache.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/preview_edit_region.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_color_sheet.dart';
import 'package:flutter/material.dart';
import 'package:mobishop_store_app/features/categories/presentation/categories_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/core/analytics/mobile_analytics.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/core/push/preview_page_state.dart';
import 'package:mobishop_store_app/core/network/store_api_exception.dart';
import 'package:mobishop_store_app/features/brands/domain/entities/store_brand.dart';
import 'package:mobishop_store_app/features/brands/presentation/providers/brands_providers.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/catalog_copy.dart';
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_product_list_provider.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_grid.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_pagination_footer.dart';
import 'package:mobishop_store_app/shared/widgets/product/shared_product_card_provider.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card_data.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_filter_sheet.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_size_sheet.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_sort_sheet.dart';
import 'package:mobishop_store_app/features/search/presentation/catalog_search_launcher.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/cms_page_chrome.dart';

class CatalogProductListScreen extends StatelessWidget {
  const CatalogProductListScreen({
    required this.request,
    super.key,
    this.showSearchField = false,
  });

  final CatalogProductListRequest request;
  final bool showSearchField;

  @override
  Widget build(BuildContext context) {
    final Uri uri = GoRouterState.of(context).uri;
    final request = CatalogPageState.restore(
      uri.queryParameters['view'],
      this.request,
    );
    final CatalogCopy copy = CatalogCopy.of(context);
    final bool isTagPage = request.tagId != null;
    final String fallbackTitle = isTagPage
        ? (copy.isArabic ? 'الوسوم' : 'Tags')
        : copy.products;
    final String title = request.title.trim().isEmpty
        ? fallbackTitle
        : request.title;
    return CmsPageLayoutLoader(
      page: 'catalog',
      builder: (BuildContext context, CmsPageLayout layout) {
        final CatalogProductListRequest effectiveRequest =
            CatalogProductListRequest(
              title: request.title,
              search: request.search,
              categoryId: request.categoryId,
              brandId: request.brandId,
              tagId: request.tagId,
              collection: request.collection,
              searchOnly: request.searchOnly,
              initialFilters: request.initialFilters,
              initialSort: request.initialSort,
              pageSize: layout
                  .element('product_grid')
                  .number('products_per_page', request.pageSize.toDouble())
                  .round(),
            );
        return CmsPageScaffold(
          layout: isTagPage ? _withTagTitle(layout, title) : layout,
          defaultTitle: title,
          actions: <CmsPageHeaderAction>[
            CmsPageHeaderAction(
              type: 'search',
              icon: Icons.search_rounded,
              tooltip: copy.search,
              onPressed: () =>
                  showCatalogSearch(context, initialQuery: request.search),
            ),
            CmsPageHeaderAction(
              type: 'cart',
              icon: Icons.shopping_bag_outlined,
              tooltip: copy.isArabic ? 'السلة' : 'Cart',
              onPressed: () => context.push('/cart'),
            ),
          ],
          body: CatalogProductListView(
            request: effectiveRequest,
            showSearchField: showSearchField,
            pageLayout: layout,
            isDiscounts: uri.path == '/discounts',
          ),
        );
      },
    );
  }

  static CmsPageLayout _withTagTitle(CmsPageLayout layout, String title) {
    final CmsPageComponent header = layout.header;
    return CmsPageLayout(
      page: layout.page,
      enabled: layout.enabled,
      settings: layout.settings,
      elements: layout.elements,
      footer: layout.footer,
      header: CmsPageComponent(
        id: header.id,
        type: header.type,
        enabled: header.enabled,
        settings: {...header.settings, 'title': title},
      ),
    );
  }
}

class CatalogProductListView extends ConsumerStatefulWidget {
  const CatalogProductListView({
    required this.request,
    super.key,
    this.showSearchField = true,
    this.pageLayout,
    this.isDiscounts = false,
  });

  final CatalogProductListRequest request;
  final bool showSearchField;
  final CmsPageLayout? pageLayout;
  final bool isDiscounts;

  @override
  ConsumerState<CatalogProductListView> createState() =>
      _CatalogProductListViewState();
}

class _CatalogProductListViewState
    extends ConsumerState<CatalogProductListView> {
  late final ScrollController _scrollController;
  late final TextEditingController _searchController;
  bool _discountPageScheduled = false;

  CmsPageLayout get _pageLayout =>
      widget.pageLayout ?? CmsPageLayout.fallback('catalog');

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController()..addListener(_onScroll);
    _searchController = TextEditingController(text: widget.request.search);
    _trackRequest(widget.request);
  }

  @override
  void didUpdateWidget(covariant CatalogProductListView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.request.search != widget.request.search) {
      _searchController.value = TextEditingValue(
        text: widget.request.search,
        selection: TextSelection.collapsed(
          offset: widget.request.search.length,
        ),
      );
    }
    if (oldWidget.request.categoryId != widget.request.categoryId) {
      _trackRequest(widget.request);
    }
  }

  void _trackRequest(CatalogProductListRequest request) {
    // Open the exact controller this route watches before starting analytics.
    // It owns paging, filters, invalidations and the single first-page read.
    ref.read(catalogProductListControllerProvider(request));
    if ((request.categoryId ?? 0) > 0) {
      ref
          .read(mobileAnalyticsProvider)
          .trackInBackground(
            'view_category',
            objectId: request.categoryId!,
            label: request.title,
          );
    }
    final String query = request.search.trim();
    if (query.isNotEmpty) {
      ref
          .read(mobileAnalyticsProvider)
          .trackInBackground('search', label: query);
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (widget.isDiscounts || !_scrollController.hasClients) return;
    final ScrollPosition position = _scrollController.position;
    final CmsPageComponent grid = _pageLayout.element('product_grid');
    if (grid.string('pagination_mode', 'load_more') == 'automatic' &&
        position.extentAfter < 520) {
      ref.read(catalogProductListControllerProvider(widget.request)).loadMore();
    }
  }

  bool _canPrefetchDiscounts(CatalogProductListState state) {
    final grid = _pageLayout.element('product_grid');
    return widget.isDiscounts &&
        grid.enabled &&
        grid.string('pagination_mode', 'load_more') == 'automatic' &&
        state.items.isNotEmpty &&
        state.hasNextPage &&
        !state.isInitialLoading &&
        !state.isRefreshing &&
        !state.isLoadingMore &&
        state.loadMoreError == null;
  }

  bool _onDiscountScroll(
    ScrollNotification notification,
    CatalogProductListController controller,
  ) {
    final metrics = notification.metrics;
    if (_discountPageScheduled ||
        notification.depth != 0 ||
        metrics.axis != Axis.vertical) {
      return false;
    }
    final forward = switch (notification) {
      ScrollUpdateNotification(:final scrollDelta) =>
        (scrollDelta ?? 0) > 0 && metrics.pixels > metrics.minScrollExtent,
      OverscrollNotification(:final overscroll) => overscroll > 0,
      _ => false,
    };
    final state = controller.state;
    // Start page two at the first forward scroll. For later pages, wait until
    // the shopper is approaching the end of the products already loaded.
    final lead = (metrics.viewportDimension * 1.5).clamp(520.0, 1040.0);
    if (!forward ||
        (state.page > 1 && metrics.extentAfter > lead) ||
        !_canPrefetchDiscounts(state)) {
      return false;
    }

    final request = widget.request;
    _discountPageScheduled = true;
    // Scroll notifications can arrive during layout. Recheck after this frame
    // so a changed query or another request cannot start stale work.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _discountPageScheduled = false;
      if (!mounted || widget.request != request) return;
      final current = controller.state;
      if (current.page == state.page &&
          current.search == state.search &&
          current.sort == state.sort &&
          current.filters == state.filters &&
          _canPrefetchDiscounts(current)) {
        unawaited(controller.loadMore());
      }
    });
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final CatalogProductListController controller = ref.watch(
      catalogProductListControllerProvider(widget.request),
    );

    return ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, Widget? child) {
        reportPreviewCatalog(
          GoRouterState.of(context).uri.toString(),
          CatalogPageState.encode(controller),
        );
        final content = _ProductListContent(
          controller: controller,
          scrollController: _scrollController,
          searchController: _searchController,
          showSearchField: widget.showSearchField,
          pageLayout: _pageLayout,
          onSearchSubmitted: (String query) {
            final String term = query.trim();
            controller.submitSearch(query);
            if (term.isNotEmpty) {
              ref
                  .read(mobileAnalyticsProvider)
                  .trackInBackground('search', label: term);
            }
          },
          onCategorySelected: (category) {
            final selected =
                controller.state.selectedChildCategoryId == category.id
                ? null
                : category.id;
            controller.selectChildCategory(selected);
            ref
                .read(mobileAnalyticsProvider)
                .trackInBackground(
                  'view_category',
                  objectId: selected ?? widget.request.categoryId!,
                  label: selected == null
                      ? widget.request.title
                      : category.name,
                );
          },
        );
        if (!widget.isDiscounts) return content;
        return NotificationListener<ScrollNotification>(
          onNotification: (notification) =>
              _onDiscountScroll(notification, controller),
          child: content,
        );
      },
    );
  }
}

class _ProductListContent extends StatelessWidget {
  const _ProductListContent({
    required this.controller,
    required this.scrollController,
    required this.searchController,
    required this.showSearchField,
    required this.pageLayout,
    required this.onSearchSubmitted,
    required this.onCategorySelected,
  });

  final CatalogProductListController controller;
  final ScrollController scrollController;
  final TextEditingController searchController;
  final bool showSearchField;
  final CmsPageLayout pageLayout;
  final ValueChanged<String> onSearchSubmitted;
  final ValueChanged<CatalogCategory> onCategorySelected;

  @override
  Widget build(BuildContext context) {
    final CatalogProductListState state = controller.state;
    final CatalogCopy copy = CatalogCopy.of(context);

    return RefreshIndicator(
      onRefresh: () => controller.loadInitial(refresh: true),
      child: CustomScrollView(
        controller: scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: <Widget>[
          if ((controller.request.categoryId ?? 0) > 0)
            SliverToBoxAdapter(
              child: CategoryProductsRail(
                categoryId: controller.request.categoryId!,
                selectedCategoryId: state.selectedChildCategoryId,
                onSelected: onCategorySelected,
              ),
            ),
          if (pageLayout.header.enabled &&
              pageLayout.header.boolean('show_count', true) &&
              !controller.isAwaitingSearch)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                child: Text(
                  !state.isInitialLoading &&
                          state.error == null &&
                          state.totalItems != null
                      ? '${copy.products} (${state.totalItems})'
                      : ' ',
                  key: const Key('catalog-page-count'),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          if (showSearchField)
            SliverToBoxAdapter(
              child: _SearchField(
                controller: searchController,
                hint: copy.searchHint,
                onSubmitted: onSearchSubmitted,
                onClear: () {
                  searchController.clear();
                  controller.submitSearch('');
                },
              ),
            ),
          if (!controller.isAwaitingSearch &&
              pageLayout.element('filter_bar').enabled)
            SliverPersistentHeader(
              pinned: pageLayout.element('filter_bar').boolean('sticky', true),
              delegate: _CatalogToolbarHeaderDelegate(
                extent: _elementExtent(
                  pageLayout.element('filter_bar'),
                  pageLayout
                      .element('filter_bar')
                      .number('block_height', 56)
                      .clamp(48, 100),
                ),
                child: CmsElementFrame(
                  component: pageLayout.element('filter_bar'),
                  child: _CatalogToolbar(
                    state: state,
                    controller: controller,
                    settings: pageLayout.element('filter_bar'),
                  ),
                ),
              ),
            ),
          if (controller.isAwaitingSearch)
            _StatusFill(
              icon: Icons.manage_search_rounded,
              title: copy.searchPrompt,
            )
          else if (state.isInitialLoading && state.items.isEmpty)
            const _CatalogLoadingGrid()
          else if (state.error != null && state.items.isEmpty)
            _StatusFill(
              icon: Icons.cloud_off_outlined,
              title: _friendlyError(copy, state.error!),
              actionLabel: copy.retry,
              onAction: controller.loadInitial,
            )
          else if (state.items.isEmpty)
            _StatusFill(
              icon: Icons.inventory_2_outlined,
              title: copy.noProducts,
              actionLabel: state.filters.isEmpty ? null : copy.reset,
              onAction: state.filters.isEmpty
                  ? null
                  : () =>
                        controller.applyFilters(const CatalogProductFilters()),
            )
          else ...<Widget>[
            if (pageLayout.element('product_grid').enabled)
              _CatalogProductGrid(
                controller: controller,
                searchController: searchController,
                items: state.items,
                settings: pageLayout.element('product_grid'),
                pageLayout: pageLayout,
              ),
            if (pageLayout
                    .element('product_grid')
                    .string('pagination_mode', 'load_more') !=
                'none')
              SliverToBoxAdapter(
                child: CatalogPaginationFooter(
                  state: state,
                  onRetry: controller.loadMore,
                  onLoadMore: controller.loadMore,
                  onLoadPage: controller.loadPage,
                  settings: pageLayout.element('product_grid'),
                ),
              ),
          ],
        ],
      ),
    );
  }

  static double _elementExtent(CmsPageComponent component, double content) {
    return content + (component.number('padding_vertical', 0).clamp(0, 40) * 2);
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.hint,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 4),
      child: TextField(
        controller: controller,
        textInputAction: TextInputAction.search,
        autocorrect: false,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(Icons.search_rounded, size: 26.4),
          suffixIcon: ListenableBuilder(
            listenable: controller,
            builder: (BuildContext context, Widget? child) =>
                controller.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).deleteButtonTooltip,
                    onPressed: onClear,
                    icon: const Icon(Icons.close_rounded),
                  ),
          ),
        ),
        onSubmitted: (String value) {
          FocusScope.of(context).unfocus();
          onSubmitted(value);
        },
      ),
    );
  }
}

class _CatalogToolbar extends ConsumerWidget {
  const _CatalogToolbar({
    required this.state,
    required this.controller,
    required this.settings,
  });

  final CatalogProductListState state;
  final CatalogProductListController controller;
  final CmsPageComponent settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CatalogCopy copy = CatalogCopy.of(context);
    final showBrand = settings.boolean('filter_brand', true);
    // A single exact SKU is usually opened immediately. Keep the multi-page
    // directory off its image path. openFilters can load it on demand.
    final exactSku =
        controller.request.searchOnly &&
        state.page == 1 &&
        !state.hasNextPage &&
        (state.totalItems ?? 1) == 1 &&
        state.items.length == 1 &&
        state.search.trim().isNotEmpty &&
        state.items.single.sku.trim().toLowerCase() ==
            state.search.trim().toLowerCase();
    if (showBrand &&
        settings.boolean('show_filter', true) &&
        !state.isInitialLoading &&
        state.error == null &&
        !exactSku) {
      ref.watch(catalogFilterBrandsProvider);
    }
    // Keep an active selection reachable for reset, even after an empty result.
    final sizes = {...state.availableSizes, ...state.filters.sizes}.toList();
    final colors = {...state.availableColors, ...state.filters.colors}.toList();
    final showSize = settings.boolean('filter_size', true);
    final showColor = settings.boolean('filter_color', false);
    final double gap = settings.number('button_gap', 8).clamp(0, 24).toDouble();
    final double iconSize = settings
        .number('icon_size', 22)
        .clamp(14, 36)
        .toDouble();
    final double widthFactor =
        settings.number('block_width', 100).clamp(40, 100).toDouble() / 100;
    final Color iconColor = _cmsColor(
      settings.string('icon_color', '#1F2933'),
      Theme.of(context).colorScheme.onSurface,
    );
    final Color borderColor = _cmsColor(
      settings.string('border_color', '#DDE3E8'),
      Theme.of(context).dividerColor,
    );
    final Color backgroundColor = _cmsColor(
      settings.string('background_color', '#FFFFFF'),
      Theme.of(context).colorScheme.surface,
    );
    final double buttonRadius = settings
        .number('button_radius', 12)
        .clamp(0, 28)
        .toDouble();
    Future<void> openSort() async {
      final CatalogSort? selected = await CatalogSortSheet.show(
        context,
        selected: state.sort,
        belowToolbar: settings.string('button_style', 'outlined') == 'flat',
      );
      if (selected != null) await controller.changeSort(selected);
    }

    Future<void> openSize() async {
      final CatalogSizeSelection? selection = await CatalogSizeSheet.show(
        context,
        options: sizes,
        selectedFilters: controller.state.filters,
        belowToolbar: settings.string('button_style', 'outlined') == 'flat',
        sizeOptionsSource: controller,
      );
      if (selection != null) await controller.applySizes(selection.options);
    }

    Future<void> openColor() async {
      if (settings.string('button_style', 'outlined') == 'flat') {
        final selection = await CatalogSizeSheet.show(
          context,
          options: colors,
          selectedFilters: state.filters,
          belowToolbar: true,
          colors: true,
        );
        if (selection != null) await controller.applyColors(selection.options);
        return;
      }
      final CatalogColorSelection? selection = await CatalogColorSheet.show(
        context,
        options: colors,
        selectedFilters: state.filters,
      );
      if (selection != null) await controller.applyColors(selection.options);
    }

    Future<void> openFilters() async {
      final brands = showBrand ? ref.read(catalogFilterBrandsProvider) : null;
      final int minorUnit = state.items.isEmpty
          ? 2
          : state.items.first.prices.currencyMinorUnit;
      final CatalogProductFilters? filters =
          await CatalogProductFilterSheet.show(
            context,
            initialFilters: state.filters,
            currencyMinorUnit: minorUnit,
            minimumAvailableMinor: state.filterData?.minimumPriceMinor ?? '',
            maximumAvailableMinor: state.filterData?.maximumPriceMinor ?? '',
            brands: brands?.value ?? const <StoreBrand>[],
            pendingBrands: brands?.isLoading == true
                ? ref
                      .read(catalogFilterBrandsProvider.future)
                      .onError((_, _) => brands?.value ?? const <StoreBrand>[])
                : null,
            availableSizes: settings.boolean('filter_size', true)
                ? state.availableSizes
                : const [],
            availableColors: settings.boolean('filter_color', true)
                ? state.availableColors
                : const [],
            loadOptions: controller.loadFilterOptions,
            showSizes: false,
            showColors: false,
            showPrice: settings.boolean('filter_price', true),
            showSale: settings.boolean('filter_sale', true),
            showBrand: showBrand,
            showTags: controller.request.tagId == null,
            sidePanel: settings.string('button_style', 'outlined') == 'flat',
          );
      if (filters != null) await controller.applyFilters(filters);
    }

    if (settings.string('button_style', 'outlined') == 'flat') {
      final List<Widget> buttons = <Widget>[
        if (settings.boolean('show_sort', true))
          _FlatToolbarButton(
            key: const Key('catalog-sort-button'),
            label: copy.sort,
            trailing: Icons.keyboard_arrow_down_rounded,
            color: iconColor,
            iconSize: iconSize,
            radius: buttonRadius,
            onPressed: openSort,
          ),
        if (showSize)
          _FlatToolbarButton(
            key: const Key('catalog-size-button'),
            label: copy.size,
            trailing: Icons.keyboard_arrow_down_rounded,
            color: iconColor,
            iconSize: iconSize,
            radius: buttonRadius,
            selected: state.filters.hasSize,
            onPressed: sizes.isEmpty ? null : openSize,
          ),
        if (showColor)
          _FlatToolbarButton(
            key: const Key('catalog-color-button'),
            label: copy.color,
            trailing: Icons.keyboard_arrow_down_rounded,
            color: iconColor,
            iconSize: iconSize,
            radius: buttonRadius,
            selected: state.filters.hasColor,
            onPressed: colors.isEmpty ? null : openColor,
          ),
        if (settings.boolean('show_filter', true))
          _FlatToolbarButton(
            key: const Key('catalog-filter-button'),
            label: copy.filter,
            trailing: Icons.tune_rounded,
            iconOffsetY: settings
                .number('filter_icon_offset_y', -2)
                .clamp(-8, 8)
                .toDouble(),
            color: iconColor,
            iconSize: iconSize,
            radius: buttonRadius,
            selected: state.filters.generalActiveCount > 0,
            onPressed: openFilters,
          ),
      ];
      return ColoredBox(
        color: backgroundColor,
        child: SizedBox(
          height: settings.number('block_height', 56).clamp(48, 100).toDouble(),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.symmetric(
                horizontal: BorderSide(
                  color: borderColor.withValues(alpha: .55),
                ),
              ),
            ),
            child: FractionallySizedBox(
              key: const Key('catalog-flat-toolbar-width'),
              widthFactor: widthFactor,
              child: Row(
                children: [
                  for (int index = 0; index < buttons.length; index++) ...[
                    if (index > 0) SizedBox(width: gap),
                    Expanded(child: buttons[index]),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }
    return ColoredBox(
      color: backgroundColor,
      child: FractionallySizedBox(
        widthFactor: widthFactor,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 10),
          child: Row(
            children: <Widget>[
              if (settings.boolean('show_filter', true))
                Expanded(
                  child: Badge(
                    isLabelVisible: state.filters.generalActiveCount > 0,
                    label: Text('${state.filters.generalActiveCount}'),
                    child: _ToolbarButton(
                      key: const Key('catalog-filter-button'),
                      icon: Icons.tune_rounded,
                      iconOffsetY: settings
                          .number('filter_icon_offset_y', -2)
                          .clamp(-8, 8),
                      iconSize: iconSize,
                      iconColor: iconColor,
                      borderColor: borderColor,
                      radius: buttonRadius,
                      label: copy.filter,
                      onPressed: openFilters,
                    ),
                  ),
                ),
              if (settings.boolean('show_filter', true) && showSize)
                SizedBox(width: gap),
              if (showSize)
                Expanded(
                  child: Badge(
                    isLabelVisible: state.filters.hasSize,
                    label: const Icon(Icons.check_rounded, size: 12),
                    child: _ToolbarButton(
                      key: const Key('catalog-size-button'),
                      icon: Icons.straighten_rounded,
                      iconSize: iconSize,
                      iconColor: iconColor,
                      borderColor: borderColor,
                      radius: buttonRadius,
                      label: copy.size,
                      onPressed: sizes.isEmpty ? null : openSize,
                    ),
                  ),
                ),
              if (showColor) ...<Widget>[
                if (settings.boolean('show_filter', true) || showSize)
                  SizedBox(width: gap),
                Expanded(
                  child: Badge(
                    isLabelVisible: state.filters.hasColor,
                    label: const Icon(Icons.check_rounded, size: 12),
                    child: _ToolbarButton(
                      key: const Key('catalog-color-button'),
                      icon: Icons.palette_outlined,
                      iconSize: iconSize,
                      iconColor: iconColor,
                      borderColor: borderColor,
                      radius: buttonRadius,
                      label: copy.color,
                      onPressed: colors.isEmpty ? null : openColor,
                    ),
                  ),
                ),
              ],
              if ((showSize ||
                      showColor ||
                      settings.boolean('show_filter', true)) &&
                  settings.boolean('show_sort', true))
                SizedBox(width: gap),
              if (settings.boolean('show_sort', true))
                Expanded(
                  child: _ToolbarButton(
                    key: const Key('catalog-sort-button'),
                    icon: Icons.swap_vert_rounded,
                    iconSize: iconSize,
                    iconColor: iconColor,
                    borderColor: borderColor,
                    radius: buttonRadius,
                    label: copy.sort,
                    onPressed: () async {
                      final CatalogSort? selected = await CatalogSortSheet.show(
                        context,
                        selected: state.sort,
                      );
                      if (selected != null) {
                        await controller.changeSort(selected);
                      }
                    },
                  ),
                ),
              if (settings.boolean('show_result_count', false) &&
                  state.totalItems != null) ...<Widget>[
                SizedBox(width: gap),
                Text(
                  '${state.totalItems}',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CatalogToolbarHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _CatalogToolbarHeaderDelegate({
    required this.child,
    required this.extent,
  });

  final Widget child;
  final double extent;

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    // Scrolling the grid should not repaint the pinned controls and shadow.
    return RepaintBoundary(
      child: Material(
        color: Theme.of(context).scaffoldBackgroundColor,
        elevation: overlapsContent ? 1 : 0,
        child: child,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _CatalogToolbarHeaderDelegate oldDelegate) {
    return oldDelegate.child != child || oldDelegate.extent != extent;
  }
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.iconSize,
    required this.iconColor,
    required this.borderColor,
    required this.radius,
    this.iconOffsetY = 0,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final double iconSize;
  final Color iconColor;
  final Color borderColor;
  final double radius;
  final double iconOffsetY;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: iconColor,
        side: BorderSide(color: borderColor),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
        minimumSize: const Size.fromHeight(48),
        padding: const EdgeInsets.symmetric(horizontal: 6),
      ),
      onPressed: onPressed,
      icon: Transform.translate(
        offset: Offset(0, iconOffsetY),
        child: Icon(icon, size: iconSize, weight: 300),
      ),
      label: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
    );
  }
}

class _FlatToolbarButton extends StatelessWidget {
  const _FlatToolbarButton({
    required this.label,
    required this.trailing,
    required this.color,
    required this.onPressed,
    required this.iconSize,
    required this.radius,
    this.iconOffsetY = 0,
    this.selected = false,
    super.key,
  });

  final String label;
  final IconData trailing;
  final Color color;
  final VoidCallback? onPressed;
  final bool selected;
  final double iconSize;
  final double radius;
  final double iconOffsetY;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: color,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        minimumSize: const Size.fromHeight(44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            const SizedBox(width: 2),
            Transform.translate(
              offset: Offset(0, iconOffsetY),
              child: Icon(trailing, size: iconSize),
            ),
          ],
        ),
      ),
    );
  }
}

// Format prices and resolve gallery URLs only when the sliver needs a row.
// Each list is scoped to one immutable product page and one card style.
class _CatalogCards extends ListBase<StoreProductCardData> {
  _CatalogCards(this.products, this.shared);

  final List<CatalogProduct> products;
  final bool shared;
  final _built = <int, StoreProductCardData>{};

  @override
  int get length => products.length;

  @override
  StoreProductCardData operator [](int index) =>
      _built[index] ??= StoreProductCardData.catalog(
        products[index],
        shared: shared,
        preferCompactCover: true,
      );

  @override
  void operator []=(int index, StoreProductCardData value) =>
      throw UnsupportedError('Immutable catalog cards');

  @override
  set length(int value) => throw UnsupportedError('Immutable catalog cards');
}

class _CatalogProductGrid extends ConsumerStatefulWidget {
  const _CatalogProductGrid({
    required this.controller,
    required this.searchController,
    required this.items,
    required this.settings,
    required this.pageLayout,
  });
  final CatalogProductListController controller;
  final TextEditingController searchController;
  final List<CatalogProduct> items;
  final CmsPageComponent settings;
  final CmsPageLayout pageLayout;

  @override
  ConsumerState<_CatalogProductGrid> createState() =>
      _CatalogProductGridState();
}

class _CatalogProductGridState extends ConsumerState<_CatalogProductGrid> {
  _CatalogCards? _cards;

  Future<void> _prepareRelated(
    CatalogProduct product,
    bool Function() visible,
  ) async {
    if (!ref.exists(catalogStoreApiClientProvider)) return;
    final cache = ref.read(catalogStoreApiClientProvider);
    if (cache is! PublicCatalogCache) return;
    final layout = await ref.read(cmsPageLayoutProvider('product').future);
    if (!mounted ||
        !visible() ||
        !layout.enabled ||
        !ref.exists(catalogStoreApiClientProvider) ||
        !identical(cache, ref.read(catalogStoreApiClientProvider))) {
      return;
    }
    final settings = layout.element('related_products');
    if (!settings.enabled) return;
    final value = settings.number('limit', 12);
    final limit =
        settings.string('limit', '').toLowerCase() == 'all' ||
            !value.isFinite ||
            value.round() < 1
        ? 12
        : value.round().clamp(1, 12).toInt();
    final query = CatalogProductQuery(
      perPage: limit,
      sort: CatalogSort.popularity,
      categoryIds: product.categories.map((c) => c.id),
      excludeIds: [product.id],
    );
    cache
        .prepareRelated(
          query.toStoreApiQuery(),
          onRows: (rows) {
            if (!visible()) return;
            final origin = Uri.tryParse(AppConfig.apiBaseUrl);
            if (origin == null ||
                origin.scheme != 'https' ||
                origin.host.isEmpty) {
              return;
            }
            final urls = <String>{};
            for (final row in rows.take(4)) {
              if (row is! Map) continue;
              final images = row['images'];
              if (images is! List || images.isEmpty) continue;
              final image = CatalogImageModel.tryParse(images.first);
              final url = image?.compactVariant;
              if (url == null ||
                  url == image?.source ||
                  url.scheme != 'https' ||
                  url.host.isEmpty ||
                  url.origin != origin.origin ||
                  url.userInfo.isNotEmpty ||
                  url.hasQuery ||
                  url.hasFragment ||
                  !url.path.startsWith('/wp-content/uploads/') ||
                  !RegExp(
                    r'\.(jpe?g|webp)$',
                    caseSensitive: false,
                  ).hasMatch(url.path) ||
                  !urls.add(url.toString())) {
                continue;
              }
              Future.sync(
                () => CachedNetworkImageProvider.defaultCacheManager
                    .getSingleFile(url.toString()),
              ).ignore();
            }
          },
        )
        .ignore();
  }

  void _prepareSearchResult() {
    final controller = widget.controller;
    final items = widget.items;
    if (kIsWeb ||
        AppConfig.isCmsPreview ||
        !controller.request.searchOnly ||
        items.length != 1) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      bool visible() =>
          mounted &&
          identical(controller, widget.controller) &&
          identical(items, controller.state.items) &&
          widget.searchController.text.trim().toLowerCase() ==
              controller.state.search.toLowerCase() &&
          ModalRoute.isCurrentOf(context) == true;
      if (!visible()) return;
      final related = controller.takeRelatedSearchMatch();
      if (related != null) {
        _prepareRelated(related, visible).ignore();
        return;
      }
      final thumbnails = await controller.takeSearchColorThumbnails();
      if (!visible()) return;
      // Use the tile's normal shared disk cache. Never decode a full photo
      // or delay the results frame for an optional preview.
      for (final url in thumbnails) {
        Future.sync(
          () => CachedNetworkImageProvider.defaultCacheManager.getSingleFile(
            url.toString(),
          ),
        ).ignore();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final shared = ref.watch(sharedProductCardProvider);
    final items = widget.items;
    final settings = widget.settings;
    final pageLayout = widget.pageLayout;
    if (!identical(_cards?.products, items) ||
        _cards?.shared != (shared != null)) {
      _cards = _CatalogCards(items, shared != null);
      _prepareSearchResult();
    }
    return CatalogProductGrid(
      items: _cards!,
      settings: settings,
      cardSettings: shared ?? settings,
      pageLayout: pageLayout,
      onTap: (index) =>
          () => context.push('/product/${items[index].id}'),
      decorateCard: (card, index) =>
          PreviewEditRegion(page: 'catalog', target: settings.id, child: card),
    );
  }
}

class _CatalogLoadingGrid extends StatelessWidget {
  const _CatalogLoadingGrid();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final double topSpacing = (MediaQuery.sizeOf(context).width * 0.05)
        .clamp(18, 24)
        .toDouble();
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(16, topSpacing, 16, 16),
      sliver: SliverGrid.builder(
        itemCount: 6,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          mainAxisExtent: 260,
        ),
        itemBuilder: (BuildContext context, int index) => DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainer,
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
    );
  }
}

class _StatusFill extends StatelessWidget {
  const _StatusFill({
    required this.icon,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Icon(icon, size: 40, color: colors.onPrimaryContainer),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.45,
                ),
              ),
              if (actionLabel != null && onAction != null) ...<Widget>[
                const SizedBox(height: 18),
                FilledButton.tonalIcon(
                  onPressed: onAction,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String _friendlyError(CatalogCopy copy, Object error) {
  if (error is CatalogRepositoryException) {
    switch (error.kind) {
      case StoreApiFailureKind.connection:
      case StoreApiFailureKind.timeout:
      case StoreApiFailureKind.certificate:
        return copy.connectionError;
      case StoreApiFailureKind.cancelled:
        return copy.storeError;
      case StoreApiFailureKind.configuration:
        return error.message;
      case StoreApiFailureKind.unauthorized:
      case StoreApiFailureKind.notFound:
      case StoreApiFailureKind.invalidResponse:
      case StoreApiFailureKind.server:
      case StoreApiFailureKind.unknown:
        return copy.storeError;
    }
  }
  return copy.storeError;
}

Color _cmsColor(String value, Color fallback) {
  final String hex = value.replaceFirst('#', '');
  final int? parsed = int.tryParse(hex, radix: 16);
  return parsed == null || hex.length != 6
      ? fallback
      : Color(0xFF000000 | parsed);
}
