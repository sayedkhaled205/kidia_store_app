import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/app/hosted_commerce_screen297.dart';
import 'product_size_chart.dart';
import 'size_option_picker.dart';
import 'size_chart_updates.dart';
import 'product_gallery_ratio.dart';
import 'product_image_gallery.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mobishop_store_app/shared/widgets/common/image_page_scroll_physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/core/analytics/mobile_analytics.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_attribute.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_variation.dart';
import 'widgets/product_option_tiles.dart';
import 'widgets/product_quantity_selector.dart';
import 'widgets/unavailable_product_option.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_card.dart';
import 'package:mobishop_store_app/features/product/application/product_detail_controller.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_footer_label.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/cms_page_chrome.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/preview_edit_region.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_commerce.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_service.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';
import 'package:mobishop_store_app/shared/widgets/common/cached_product_image_preview.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_badge.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

typedef ProductWishlistToggleCallback =
    Future<bool> Function(CatalogProduct product);
typedef ProductWishlistStatusCallback = Future<bool> Function(int productId);

class ProductDetailScreen extends ConsumerStatefulWidget {
  const ProductDetailScreen({
    required this.productId,
    required this.repository,
    super.key,
    this.onAddToCart,
    this.onReviewsRequested,
    this.onRelatedProductsRequested,
    this.onShareRequested,
    this.onWishlistToggle,
    this.isWishlisted,
    this.wishlistIdentity,
  });

  final int productId;
  final CatalogRepository repository;
  final ProductAddToCartCallback? onAddToCart;
  final ValueChanged<CatalogProduct>? onReviewsRequested;
  final ValueChanged<CatalogProduct>? onRelatedProductsRequested;
  final ValueChanged<CatalogProduct>? onShareRequested;
  final ProductWishlistToggleCallback? onWishlistToggle;
  final ProductWishlistStatusCallback? isWishlisted;
  final Object? wishlistIdentity;

  @override
  ConsumerState<ProductDetailScreen> createState() =>
      _ProductDetailScreenState();
}

class _ProductDetailScreenState extends ConsumerState<ProductDetailScreen> {
  late ProductDetailController _controller;
  bool _isWishlisted = false;
  bool _isWishlistMutating = false;
  int _wishlistRevision = 0;
  bool _footerHidden = false;
  int _trackedProductId = 0;
  VoidCallback _finishLoadMeasurement = () {};
  GlobalKey _galleryKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _createController();
    _loadWishlistState();
  }

  @override
  void didUpdateWidget(ProductDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.productId != widget.productId ||
        !identical(oldWidget.repository, widget.repository)) {
      _controller.detailChanges.removeListener(_onControllerChanged);
      _controller.dispose();
      _createController();
    }
    if (oldWidget.productId != widget.productId ||
        !identical(oldWidget.repository, widget.repository) ||
        oldWidget.wishlistIdentity != widget.wishlistIdentity ||
        (widget.wishlistIdentity == null &&
            oldWidget.isWishlisted != widget.isWishlisted)) {
      _isWishlisted = false;
      _isWishlistMutating = false;
      _loadWishlistState();
    }
  }

  void _createController() {
    _finishLoadMeasurement = ref
        .read(telemetryServiceProvider)
        .startDuration('product_load');
    _galleryKey = GlobalKey();
    _footerHidden = false;
    _controller = ProductDetailController(
      repository: widget.repository,
      productId: widget.productId,
    );
    _controller.detailChanges.addListener(_onControllerChanged);
    _controller.load();
  }

  void _onControllerChanged() {
    final CatalogProduct? product = _controller.product;
    if (product != null && _trackedProductId != product.id) {
      _finishLoadMeasurement();
      _trackedProductId = product.id;
      ref.read(telemetryServiceProvider).track(telemetryProduct(product));
      ref
          .read(mobileAnalyticsProvider)
          .trackInBackground(
            'view_item',
            objectId: product.id,
            label: product.name,
          );
    }
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _controller.detailChanges.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final _ProductCopy copy = _ProductCopy.of(context);
    // Opening the gallery pauses size data updates. Keep the expensive
    // product layout out of that visibility subscription.
    return Consumer(
      builder: (context, ref, child) {
        if (_controller.product?.hasSizeGuideRevisionFile == true &&
            TickerMode.valuesOf(context).enabled) {
          watchChartChanges(ref, widget.productId);
        }
        return child!;
      },
      child: _productLayout(copy),
    );
  }

  Widget _productLayout(_ProductCopy copy) {
    return CmsPageLayoutLoader(
      page: 'product',
      builder: (BuildContext context, CmsPageLayout layout) => CmsPageScaffold(
        layout: layout,
        defaultTitle: copy.description,
        backgroundColor: _cmsColor(
          layout.string('page_background_color', '#FFFFFF'),
          Colors.white,
        ),
        actions: _buildCmsActions(context, copy),
        body: NotificationListener<ScrollUpdateNotification>(
          onNotification: (ScrollUpdateNotification notification) {
            if (_controller.status != ProductDetailStatus.success ||
                !layout.footer.boolean('hide_on_scroll', false) ||
                notification.scrollDelta == null) {
              return false;
            }
            final bool hidden = notification.scrollDelta! > 0;
            if (hidden != _footerHidden) setState(() => _footerHidden = hidden);
            return false;
          },
          child: _buildBody(copy, layout),
        ),
        bottomNavigationBar:
            layout.footer.enabled &&
                layout.footer.string('style', 'product_action') ==
                    'product_action' &&
                !(_footerHidden &&
                    layout.footer.boolean('hide_on_scroll', false)) &&
                _controller.status == ProductDetailStatus.success &&
                _controller.product != null
            ? _PurchaseBar(
                controller: _controller,
                footer: layout.footer,
                hasCartConnection: widget.onAddToCart != null,
                quantityBelowOptions: showsQuantityBelowOptions(
                  layout.element('variations'),
                ),
                copy: copy,
                onPressed: _handlePurchasePressed,
                onShare: () => _showShareSheet(_controller.product!),
                onLike: widget.onWishlistToggle == null || _isWishlistMutating
                    ? null
                    : () => _toggleWishlist(_controller.product!),
                isLiked: _isWishlisted,
              )
            : null,
      ),
    );
  }

  List<CmsPageHeaderAction> _buildCmsActions(
    BuildContext context,
    _ProductCopy copy,
  ) {
    final CatalogProduct? product = _controller.product;
    return <CmsPageHeaderAction>[
      CmsPageHeaderAction(
        type: 'support',
        icon: Icons.headset_mic_outlined,
        tooltip: copy.arabic ? 'خدمة العملاء' : 'Customer service',
        onPressed: () => context.push('/support'),
      ),
      if (product != null)
        CmsPageHeaderAction(
          type: 'share',
          icon: Icons.ios_share_outlined,
          tooltip: copy.share,
          onPressed: () => _showShareSheet(product),
        ),
      if (product != null && widget.onWishlistToggle != null)
        CmsPageHeaderAction(
          key: const Key('product-wishlist-button'),
          type: 'wishlist',
          icon: _isWishlisted
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded,
          color: _isWishlisted ? Colors.red : null,
          tooltip: copy.save,
          onPressed: _isWishlistMutating
              ? () {}
              : () => _toggleWishlist(product),
        ),
      CmsPageHeaderAction(
        key: const Key('product-cart-button'),
        type: 'cart',
        icon: Icons.shopping_bag_outlined,
        tooltip: copy.arabic ? 'السلة' : 'Cart',
        onPressed: () => context.push('/cart'),
      ),
    ];
  }

  Future<void> _showShareSheet(CatalogProduct product) async {
    widget.onShareRequested?.call(product);
    final Uri? link = product.permalink;
    if (link == null || !mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) => _ProductShareSheet(product: product),
    );
  }

  Widget _buildBody(_ProductCopy copy, CmsPageLayout layout) {
    switch (_controller.status) {
      case ProductDetailStatus.initial:
      case ProductDetailStatus.loading:
        return _buildLoadingBody(copy, layout);
      case ProductDetailStatus.empty:
        return _ProductEmpty(copy: copy);
      case ProductDetailStatus.failure:
        return _ProductFailure(
          message: _controller.loadError ?? copy.loadFailure,
          retryLabel: copy.retry,
          onRetry: _controller.load,
        );
      case ProductDetailStatus.success:
        final CatalogProduct? product = _controller.product;
        if (product == null) {
          return _ProductEmpty(copy: copy);
        }
        return _ProductContent(
          controller: _controller,
          repository: widget.repository,
          product: product,
          copy: copy,
          pageLayout: layout,
          galleryKey: _galleryKey,
          onReviewsRequested: widget.onReviewsRequested,
          onRelatedProductsRequested: widget.onRelatedProductsRequested,
        );
    }
  }

  Widget _buildLoadingBody(_ProductCopy copy, CmsPageLayout layout) {
    final repository = widget.repository;
    final gallery = layout.element('image_gallery');
    if (!gallery.enabled || repository is! CatalogProductImagePreviewSource) {
      return _ProductLoading(copy: copy);
    }
    final images = (repository as CatalogProductImagePreviewSource)
        .cachedProductImages(widget.productId);
    if (images.isEmpty) return _ProductLoading(copy: copy);

    // Start the original image in parallel with the authoritative detail read.
    // Only images are reused: price, options and purchasing still await load().
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: _ProductGallery(
            key: _galleryKey,
            images: images,
            productName: '',
            settings: gallery,
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _ProductLoading(copy: copy),
          ),
        ),
      ],
    );
  }

  Future<void> _handlePurchasePressed() async {
    final CatalogProduct? product = _controller.product;
    if (product == null) {
      return;
    }
    if (usesHostedOdooCart297) {
      await openHostedProduct297(context, ref, product.permalink);
      return;
    }
    if (product.hasVariations && !_controller.canAddToCart) {
      _controller.clearAddError();
      final bool chooseComplete =
          await showModalBottomSheet<bool>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (BuildContext context) => _ProductOptionsSheet(
              controller: _controller,
              copy: _ProductCopy.of(context),
            ),
          ) ??
          false;
      if (!mounted || !chooseComplete) {
        return;
      }
    }
    await _addToCart();
  }

  Future<void> _addToCart() async {
    if (usesHostedOdooCart297) {
      await openHostedProduct297(context, ref, _controller.product?.permalink);
      return;
    }
    await _controller.addToCart(widget.onAddToCart);
  }

  Future<void> _loadWishlistState() async {
    final revision = ++_wishlistRevision;
    final ProductWishlistStatusCallback? lookup = widget.isWishlisted;
    if (lookup == null) {
      return;
    }
    try {
      final bool saved = await lookup(widget.productId);
      if (mounted && revision == _wishlistRevision) {
        setState(() => _isWishlisted = saved);
      }
    } catch (_) {
      // Wishlist availability must never block product browsing.
    }
  }

  Future<void> _toggleWishlist(CatalogProduct product) async {
    final ProductWishlistToggleCallback? toggle = widget.onWishlistToggle;
    if (toggle == null || _isWishlistMutating) {
      return;
    }
    final bool previous = _isWishlisted;
    final revision = ++_wishlistRevision;
    setState(() {
      _isWishlistMutating = true;
      _isWishlisted = !previous;
    });
    try {
      final bool saved = await toggle(product);
      if (mounted && revision == _wishlistRevision) {
        setState(() => _isWishlisted = saved);
      }
    } catch (_) {
      if (mounted && revision == _wishlistRevision) {
        setState(() => _isWishlisted = previous);
      }
    } finally {
      if (mounted && revision == _wishlistRevision) {
        setState(() => _isWishlistMutating = false);
      } else if (mounted &&
          product.id == widget.productId &&
          !_isWishlistMutating) {
        // Signing in can change the owner while the requested save continues.
        // Re-read the current owner instead of applying the old callback result.
        _loadWishlistState();
      }
    }
  }
}

class _ProductContent extends StatefulWidget {
  const _ProductContent({
    required this.controller,
    required this.repository,
    required this.product,
    required this.copy,
    required this.pageLayout,
    required this.galleryKey,
    this.onReviewsRequested,
    this.onRelatedProductsRequested,
  });

  final ProductDetailController controller;
  final CatalogRepository repository;
  final CatalogProduct product;
  final _ProductCopy copy;
  final CmsPageLayout pageLayout;
  final GlobalKey galleryKey;
  final ValueChanged<CatalogProduct>? onReviewsRequested;
  final ValueChanged<CatalogProduct>? onRelatedProductsRequested;

  @override
  State<_ProductContent> createState() => _ProductContentState();
}

class _ProductContentState extends State<_ProductContent> {
  final GlobalKey overviewKey = GlobalKey();
  final GlobalKey variationsKey = GlobalKey();
  final GlobalKey descriptionKey = GlobalKey();
  final GlobalKey reviewsKey = GlobalKey();
  final GlobalKey recommendKey = GlobalKey();

  // Never walk the whole gallery or download every variant. Bring forward
  // at most two distinct likely images, using the exact full-screen cache key.
  final _warmed = <Uri>{};

  void _warmGallery(
    List<CatalogImage> images,
    List<ProductOptionGroup> groups,
  ) {
    if (images.isEmpty || _warmed.length >= 2) return;
    final current = images.first.source;
    final candidates = <Uri>{};
    for (final group in groups.where((g) => g.isColor)) {
      for (final option in group.values.take(3)) {
        final image = widget.controller.imageForOption(group.key, option.value);
        if (image != null && image.source != current) {
          candidates.add(image.source);
          break;
        }
      }
      break;
    }
    if (images.length > 1) candidates.add(images[1].source);
    for (final url in candidates) {
      if (_warmed.length >= 2) break;
      if (url.scheme != 'https' || !_warmed.add(url)) continue;
      final productId = widget.product.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            widget.product.id != productId ||
            !TickerMode.getValuesNotifier(context).value.enabled) {
          return;
        }
        unawaited(
          precacheImage(
            CachedNetworkImageProvider(url.toString()),
            context,
            onError: (_, _) {},
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final repository = widget.repository;
    final product = widget.product;
    final copy = widget.copy;
    final pageLayout = widget.pageLayout;
    final onReviewsRequested = widget.onReviewsRequested;
    final onRelatedProductsRequested = widget.onRelatedProductsRequested;
    final CatalogVariation? variation = controller.selectedVariation;
    final List<CatalogImage> images = _displayImages(
      product.images,
      controller.selectedImage,
    );
    final CatalogMoney money = controller.displayedPrice ?? product.prices;
    final bool inStock = variation?.isInStock ?? product.isInStock;
    final CmsPageComponent gallerySettings = pageLayout.element(
      'image_gallery',
    );
    final CmsPageComponent tabsSettings = pageLayout.element('product_tabs');
    final CmsPageComponent summarySettings = pageLayout.element(
      'product_summary',
    );
    final CmsPageComponent variationSettings = pageLayout.element('variations');
    final showBrand =
        summarySettings.boolean('show_brand', true) &&
        product.brands.isNotEmpty;
    final showTags =
        summarySettings.boolean('show_tags', true) && product.tags.isNotEmpty;
    final String variationEan = variation?.ean?.trim() ?? '';
    final String ean = variationEan.isNotEmpty
        ? variationEan
        : product.ean.trim();
    final showSku =
        summarySettings.enabled &&
        summarySettings.boolean('show_sku', false) &&
        product.sku.trim().isNotEmpty;
    final showEan =
        summarySettings.enabled &&
        summarySettings.boolean('show_ean', false) &&
        ean.isNotEmpty;
    final optionGroups = _orderedOptions(controller);
    if (gallerySettings.enabled) _warmGallery(images, optionGroups);
    final chart = _visibleSizeChart(controller, variationSettings);
    final labels = controller.selectedAttributeLabels;
    final String? selectedColor = optionGroups
        .where((group) => group.isColor)
        .map((group) => labels[group.key])
        .whereType<String>()
        .firstOrNull;
    final bool quantityBelowOptions = showsQuantityBelowOptions(
      variationSettings,
    );
    final bool showVariations =
        !usesHostedOdooCart297 &&
        variationSettings.enabled &&
        (optionGroups.isNotEmpty || quantityBelowOptions || chart != null);
    // A tab must point to a section that is actually present, including when
    // the merchant has given that tab a custom label.
    final List<_ProductTabConfig> tabs = _productTabConfigs(tabsSettings)
        .where(
          (tab) => switch (tab.target) {
            'reviews' => pageLayout.element('reviews').enabled,
            'recommend' => pageLayout.element('related_products').enabled,
            'description' => pageLayout.element('description').enabled,
            'variations' => showVariations,
            _ => pageLayout.element('product_summary').enabled,
          },
        )
        .toList(growable: false);
    final bool summaryBeforeTabs = tabsSettings.boolean('after_summary', false);
    Widget summary() => CmsElementFrame(
      key: overviewKey,
      component: summarySettings,
      child: _PatPatProductSummary(
        product: product,
        variation: variation,
        money: money,
        inStock: inStock,
        selectedColor: selectedColor,
        settings: summarySettings,
        copy: copy,
      ),
    );

    void openTab(String target) {
      final GlobalKey key = switch (target) {
        'variations' => variationsKey,
        'description' => descriptionKey,
        'reviews' => reviewsKey,
        'recommend' => recommendKey,
        _ => overviewKey,
      };
      final BuildContext? destination = key.currentContext;
      if (destination != null) {
        Scrollable.ensureVisible(
          destination,
          duration: target == 'recommend' && _quickProductNavigation
              ? const Duration(milliseconds: 65)
              : const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          // A long grid makes a fractional alignment scroll past its title.
          // Anchor its leading edge below the pinned tabs.
          alignment: target == 'recommend' ? 0 : .08,
        );
      }
    }

    return CustomScrollView(
      key: const Key('product-detail-scroll'),
      slivers: <Widget>[
        if (gallerySettings.enabled)
          SliverToBoxAdapter(
            child: _ProductGallery(
              key: widget.galleryKey,
              images: images,
              productName: product.name,
              settings: gallerySettings,
            ),
          ),
        if (summaryBeforeTabs && summarySettings.enabled)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: pageLayout
                    .number('content_horizontal_padding', 20)
                    .clamp(0, 40)
                    .toDouble(),
                vertical: 16,
              ),
              child: summary(),
            ),
          ),
        if (tabsSettings.enabled && tabs.isNotEmpty)
          SliverPersistentHeader(
            pinned: tabsSettings.boolean('sticky', true),
            delegate: _ProductTabsDelegate(
              settings: tabsSettings,
              tabs: tabs,
              onSelected: openTab,
            ),
          ),
        SliverPadding(
          padding: EdgeInsetsDirectional.fromSTEB(
            pageLayout
                .number('content_horizontal_padding', 20)
                .clamp(0, 40)
                .toDouble(),
            20,
            pageLayout
                .number('content_horizontal_padding', 20)
                .clamp(0, 40)
                .toDouble(),
            12,
          ),
          // These are a bounded set of product sections, not a catalog list.
          // Mount their anchors up front so tabs can reach an off-screen section
          // on the first tap, even after a long product description.
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (!summaryBeforeTabs && summarySettings.enabled) summary(),
                if (showVariations) ...<Widget>[
                  const SizedBox(height: 24),
                  CmsElementFrame(
                    key: variationsKey,
                    component: variationSettings,
                    child: Column(
                      children: <Widget>[
                        for (final ProductOptionGroup group in optionGroups)
                          _ProductOptionPicker(
                            group: group,
                            controller: controller,
                            settings: variationSettings,
                          ),
                        if (chart != null && !optionGroups.any((g) => g.isSize))
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: _SizeChartButton(
                              controller: controller,
                              settings: variationSettings,
                            ),
                          ),
                        if (product.hasVariations &&
                            showsAvailableQuantity(variationSettings))
                          ProductAvailabilityNotice(
                            controller: controller,
                            variations: variationSettings,
                          ),
                        if (quantityBelowOptions) ...<Widget>[
                          if (optionGroups.isNotEmpty)
                            const SizedBox(height: 12),
                          ProductQuantitySelector(controller: controller),
                        ],
                      ],
                    ),
                  ),
                ],
                if (!usesHostedOdooCart297 &&
                    !quantityBelowOptions &&
                    pageLayout.element('purchase_bar').enabled &&
                    pageLayout
                        .element('purchase_bar')
                        .boolean('show_quantity', true)) ...[
                  const SizedBox(height: 18),
                  CmsElementFrame(
                    component: pageLayout.element('purchase_bar'),
                    child: ProductQuantitySelector(controller: controller),
                  ),
                ],
                if (product.hasVariations &&
                    controller.selectionComplete &&
                    controller.selectedVariation == null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    copy.unavailableCombination,
                    key: const Key('variation-unavailable-message'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                SizedBox(
                  height:
                      pageLayout
                              .element('variations')
                              .string('style', 'chips') ==
                          'tiles'
                      ? 12
                      : 28,
                ),
                if (showBrand || showTags || showSku || showEan) ...[
                  PreviewEditRegion(
                    page: 'product',
                    target: summarySettings.id,
                    child: _ProductMetadata(
                      product: product,
                      copy: copy,
                      showBrand: showBrand,
                      showTags: showTags,
                      sku: showSku ? product.sku.trim() : '',
                      ean: showEan ? ean : '',
                      parentFallback: variation != null && variationEan.isEmpty,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (pageLayout.element('description').enabled)
                  CmsElementFrame(
                    key: descriptionKey,
                    component: pageLayout.element('description'),
                    child: _DetailsSection(
                      product: product,
                      copy: copy,
                      settings: pageLayout.element('description'),
                    ),
                  ),
                const SizedBox(height: 18),
                if (pageLayout.element('reviews').enabled)
                  CmsElementFrame(
                    key: reviewsKey,
                    component: pageLayout.element('reviews'),
                    child: _ProductReviewsSummary(
                      product: product,
                      settings: pageLayout.element('reviews'),
                      onPressed: onReviewsRequested == null
                          ? null
                          : () => onReviewsRequested(product),
                    ),
                  ),
                if (pageLayout.element('reviews').enabled)
                  const SizedBox(height: 18),
                if (pageLayout.element('related_products').enabled)
                  CmsElementFrame(
                    key: recommendKey,
                    component: pageLayout.element('related_products'),
                    child: _RelatedProductsSection(
                      repository: repository,
                      product: product,
                      settings: pageLayout.element('related_products'),
                      onMore: onRelatedProductsRequested == null
                          ? null
                          : () => onRelatedProductsRequested(product),
                    ),
                  ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static List<CatalogImage> _displayImages(
    List<CatalogImage> productImages,
    CatalogImage? selectedImage,
  ) {
    final Map<String, CatalogImage> images = <String, CatalogImage>{};
    if (selectedImage != null) {
      images[selectedImage.source.toString()] = selectedImage;
    }
    for (final CatalogImage image in productImages) {
      images.putIfAbsent(image.source.toString(), () => image);
    }
    return List<CatalogImage>.unmodifiable(images.values);
  }
}

class _ProductTabsDelegate extends SliverPersistentHeaderDelegate {
  const _ProductTabsDelegate({
    required this.settings,
    required this.tabs,
    required this.onSelected,
  });

  final CmsPageComponent settings;
  final List<_ProductTabConfig> tabs;
  final ValueChanged<String> onSelected;

  @override
  double get minExtent =>
      settings.number('height', 64).clamp(44.0, 88.0) +
      2 * settings.number('padding_vertical', 0).clamp(0.0, 40.0) +
      settings.number('space_up', 0).clamp(0.0, 80.0) +
      settings.number('space_down', 0).clamp(0.0, 80.0);

  @override
  double get maxExtent => minExtent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return CmsElementFrame(
      component: settings,
      child: _ProductTabsBar(
        settings: settings,
        tabs: tabs,
        onSelected: onSelected,
        elevated: overlapsContent,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _ProductTabsDelegate oldDelegate) =>
      oldDelegate.settings.settings != settings.settings ||
      oldDelegate.tabs != tabs ||
      oldDelegate.onSelected != onSelected;
}

class _ProductTabConfig {
  const _ProductTabConfig({required this.label, required this.target});

  final String label;
  final String target;

  @override
  bool operator ==(Object other) =>
      other is _ProductTabConfig &&
      other.label == label &&
      other.target == target;

  @override
  int get hashCode => Object.hash(label, target);
}

List<_ProductTabConfig> _productTabConfigs(CmsPageComponent settings) {
  final dynamic raw = settings.settings['tabs_json'];
  dynamic decoded = raw;
  if (raw is String && raw.trim().isNotEmpty) {
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      decoded = null;
    }
  }
  final Set<String> targets = <String>{
    'overview',
    'variations',
    'description',
    'reviews',
    'recommend',
  };
  if (decoded is List) {
    final List<_ProductTabConfig> tabs = decoded
        .whereType<Map>()
        .where((Map tab) => tab['enabled'] != false)
        .map((Map tab) {
          final String label = '${tab['label'] ?? ''}'.trim();
          final String target = '${tab['target'] ?? 'overview'}'.trim();
          return label.isEmpty || !targets.contains(target)
              ? null
              : _ProductTabConfig(label: label, target: target);
        })
        .whereType<_ProductTabConfig>()
        .take(10)
        .toList(growable: false);
    return tabs;
  }
  return <_ProductTabConfig>[
    _ProductTabConfig(
      label: settings.string('overview_label', 'Overview'),
      target: 'overview',
    ),
    _ProductTabConfig(
      label: settings.string('reviews_label', 'Reviews'),
      target: 'reviews',
    ),
    _ProductTabConfig(
      label: settings.string('recommend_label', 'Recommend'),
      target: 'recommend',
    ),
  ];
}

class _ProductTabsBar extends StatefulWidget {
  const _ProductTabsBar({
    required this.settings,
    required this.tabs,
    required this.onSelected,
    required this.elevated,
  });

  final CmsPageComponent settings;
  final List<_ProductTabConfig> tabs;
  final ValueChanged<String> onSelected;
  final bool elevated;

  @override
  State<_ProductTabsBar> createState() => _ProductTabsBarState();
}

class _ProductTabsBarState extends State<_ProductTabsBar> {
  late String _selectedTarget = widget.tabs.first.target;

  @override
  void didUpdateWidget(covariant _ProductTabsBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.tabs.any(
      (_ProductTabConfig tab) => tab.target == _selectedTarget,
    )) {
      _selectedTarget = widget.tabs.first.target;
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color active = _cmsColor(
      widget.settings.string('active_color', '#1D1D1D'),
      const Color(0xFF1D1D1D),
    );
    final Color inactive = _cmsColor(
      widget.settings.string('inactive_color', '#6B6B6B'),
      const Color(0xFF6B6B6B),
    );
    final double minimumWidth =
        MediaQuery.sizeOf(context).width / widget.tabs.length.clamp(1, 3);
    return Material(
      color: _cmsColor(
        widget.settings.string('background_color', '#FFFFFF'),
        Colors.white,
      ),
      elevation: widget.elevated ? 2 : 0,
      child: ListView.builder(
        key: const Key('product-tabs'),
        scrollDirection: Axis.horizontal,
        itemCount: widget.tabs.length,
        itemBuilder: (BuildContext context, int index) {
          final _ProductTabConfig tab = widget.tabs[index];
          final bool selected = tab.target == _selectedTarget;
          return SizedBox(
            width: minimumWidth.clamp(88, 180).toDouble(),
            child: InkWell(
              key: Key('product-tab-${tab.target}-$index'),
              onTap: () {
                setState(() => _selectedTarget = tab.target);
                widget.onSelected(tab.target);
              },
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: <Widget>[
                  Center(
                    child: Text(
                      tab.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected ? active : inactive,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  if (selected)
                    Container(
                      width: widget.settings
                          .number('indicator_width', 96)
                          .clamp(24, 160),
                      height: 3,
                      color: active,
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PatPatProductSummary extends StatelessWidget {
  const _PatPatProductSummary({
    required this.product,
    required this.variation,
    required this.money,
    required this.inStock,
    required this.selectedColor,
    required this.settings,
    required this.copy,
  });

  final CatalogProduct product;
  final CatalogVariation? variation;
  final CatalogMoney money;
  final bool inStock;
  final String? selectedColor;
  final CmsPageComponent settings;
  final _ProductCopy copy;

  @override
  Widget build(BuildContext context) {
    final double priceSize = settings.number('price_size', 25).clamp(14, 36);
    final double nameSize = settings.number('name_size', 18).clamp(12, 28);
    final showPrice = settings.boolean('show_price', true);
    final showRegularPrice =
        settings.boolean('show_regular_price', true) && money.isDiscounted;
    final String price = money.displayAmount(money.priceMinor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (settings.boolean('show_badge', false) &&
            (product.isOnSale || !inStock)) ...<Widget>[
          _ProductBadges(product: product, variation: variation, copy: copy),
          const SizedBox(height: 12),
        ],
        // Wrap the rating first so the two prices always travel together.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 6,
          children: [
            if (showPrice || showRegularPrice)
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showPrice)
                      Text(
                        price,
                        key: const Key('product-current-price'),
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: priceSize,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    if (showPrice && showRegularPrice)
                      const SizedBox(width: 10),
                    if (showRegularPrice)
                      Text(
                        money.displayAmount(money.regularPriceMinor),
                        key: const Key('product-regular-price'),
                        maxLines: 1,
                        style: const TextStyle(
                          color: Colors.grey,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                  ],
                ),
              ),
            if (settings.boolean('show_rating', true) &&
                product.averageRating > 0)
              _CompactRating(
                rating: product.averageRating,
                count: settings.boolean('show_review_count', true)
                    ? product.reviewCount
                    : null,
              ),
          ],
        ),
        if (settings.boolean('show_name', true)) ...<Widget>[
          const SizedBox(height: 20),
          Text(
            product.name,
            style: TextStyle(
              fontSize: nameSize,
              height: 1.35,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
        if (settings.boolean('show_selected_color', true) &&
            selectedColor != null) ...<Widget>[
          const SizedBox(height: 18),
          Text(
            '${copy.color}   $selectedColor',
            key: const Key('product-selected-color'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ],
        if (settings.boolean('show_stock', false)) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            inStock ? copy.inStock : copy.outOfStock,
            key: const Key('product-stock-status'),
            style: TextStyle(
              color: inStock
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.error,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ],
    );
  }
}

class _CompactRating extends StatelessWidget {
  const _CompactRating({required this.rating, this.count});
  final double rating;
  final int? count;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      for (int index = 1; index <= 5; index++)
        Icon(
          rating >= index ? Icons.star_rounded : Icons.star_border_rounded,
          size: 19,
          color: const Color(0xFF1D1D1D),
        ),
      if (count != null) ...<Widget>[
        const SizedBox(width: 6),
        Text(
          '$count',
          style: const TextStyle(decoration: TextDecoration.underline),
        ),
      ],
    ],
  );
}

class _ProductReviewsSummary extends StatelessWidget {
  const _ProductReviewsSummary({
    required this.product,
    required this.settings,
    this.onPressed,
  });
  final CatalogProduct product;
  final CmsPageComponent settings;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final String title = settings.string('title', 'Reviews');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ListTile(
          key: const Key('product-reviews-button'),
          contentPadding: EdgeInsets.zero,
          title: Text(
            '$title (${product.reviewCount})',
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
          ),
          trailing: onPressed == null
              ? null
              : const Icon(Icons.chevron_right_rounded),
          onTap: onPressed,
        ),
        if (settings.boolean('show_summary', true))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 112,
                  child: Column(
                    children: <Widget>[
                      Text(
                        product.averageRating.toStringAsFixed(1),
                        style: const TextStyle(
                          fontSize: 44,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      _CompactRating(rating: product.averageRating),
                    ],
                  ),
                ),
                if (settings.boolean('show_fit_summary', true))
                  Expanded(child: _FitSummary(settings: settings)),
              ],
            ),
          ),
      ],
    );
  }
}

class _FitSummary extends StatelessWidget {
  const _FitSummary({required this.settings});
  final CmsPageComponent settings;
  @override
  Widget build(BuildContext context) => Column(
    children: <Widget>[
      _fitRow(
        Localizations.localeOf(context).languageCode == 'ar' ? 'صغير' : 'Small',
        settings.number('fit_small_percent', 1).clamp(0, 100) / 100,
      ),
      _fitRow(
        Localizations.localeOf(context).languageCode == 'ar'
            ? 'المقاس مناسب'
            : 'True to size',
        settings.number('fit_true_percent', 99).clamp(0, 100) / 100,
      ),
      _fitRow(
        Localizations.localeOf(context).languageCode == 'ar' ? 'كبير' : 'Large',
        settings.number('fit_large_percent', 0).clamp(0, 100) / 100,
      ),
    ],
  );

  Widget _fitRow(String label, double value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: <Widget>[
        SizedBox(width: 88, child: Text(label, textAlign: TextAlign.end)),
        const SizedBox(width: 8),
        Expanded(
          child: LinearProgressIndicator(
            value: value,
            minHeight: 5,
            color: const Color(0xFF1D1D1D),
            backgroundColor: const Color(0xFFE8E8E8),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(width: 32, child: Text('${(value * 100).round()}%')),
      ],
    ),
  );
}

class _RelatedProductsSection extends StatefulWidget {
  const _RelatedProductsSection({
    required this.repository,
    required this.product,
    required this.settings,
    this.onMore,
  });
  final CatalogRepository repository;
  final CatalogProduct product;
  final CmsPageComponent settings;
  final VoidCallback? onMore;

  @override
  State<_RelatedProductsSection> createState() =>
      _RelatedProductsSectionState();
}

class _RelatedProductsSectionState extends State<_RelatedProductsSection> {
  late Future<List<CatalogProduct>> _products;

  @override
  void initState() {
    super.initState();
    _products = _load();
  }

  @override
  void didUpdateWidget(covariant _RelatedProductsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.product.id != widget.product.id ||
        oldWidget.repository != widget.repository) {
      _products = _load();
    }
  }

  Future<List<CatalogProduct>> _load() async {
    final page = await widget.repository
        .getProducts(
          CatalogProductQuery(
            perPage: 4,
            categoryIds: widget.product.categories.map(
              (category) => category.id,
            ),
            excludeIds: <int>[widget.product.id],
            sort: CatalogSort.popularity,
          ),
        )
        .timeout(const Duration(seconds: 8));
    return page.items;
  }

  void _retry() {
    setState(() {
      _products = _load();
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<CatalogProduct>>(
    future: _products,
    builder:
        (BuildContext context, AsyncSnapshot<List<CatalogProduct>> snapshot) {
          final List<CatalogProduct> products =
              snapshot.data ?? const <CatalogProduct>[];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              InkWell(
                key: const Key('related-products-button'),
                onTap: widget.onMore,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    cmsFooterLabel(
                      widget.settings.string('title', 'You may also like'),
                      Localizations.localeOf(context).languageCode == 'ar'
                          ? 'قد يعجبك أيضًا'
                          : 'You may also like',
                      const ['You may also like', 'قد يعجبك أيضًا'],
                    ),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
              if (snapshot.connectionState == ConnectionState.waiting)
                // Keep the tab destination reachable before the first
                // network response increases the grid's scroll extent.
                SizedBox(
                  height: MediaQuery.sizeOf(context).height,
                  child: const Center(child: CircularProgressIndicator()),
                )
              else if (snapshot.hasError)
                SizedBox(
                  height: 100,
                  child: Center(
                    child: TextButton.icon(
                      key: const Key('related-products-retry'),
                      onPressed: _retry,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(
                        Localizations.localeOf(context).languageCode == 'ar'
                            ? 'إعادة المحاولة'
                            : 'Retry',
                      ),
                    ),
                  ),
                )
              else if (products.isNotEmpty)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = widget.settings
                        .number('columns', 2)
                        .clamp(1, 3)
                        .round();
                    final gap = widget.settings
                        .number('gap', 2)
                        .clamp(0, 24)
                        .toDouble();
                    final width =
                        (constraints.maxWidth - gap * (columns - 1)) / columns;
                    final saved = widget.settings.settings;
                    final cardOverrides = <String, dynamic>{
                      ...saved,
                      if (saved.containsKey('show_quick_add') ||
                          saved.containsKey('quick_add_enabled'))
                        'quick_add_enabled':
                            widget.settings.boolean('show_quick_add', true) &&
                            widget.settings.boolean('quick_add_enabled', true),
                    };
                    final cardSettings = CmsPageComponent(
                      id: widget.settings.id,
                      type: widget.settings.type,
                      enabled: widget.settings.enabled,
                      settings: <String, dynamic>{
                        'card_style': 'minimal',
                        'card_radius': 0,
                        'show_name': false,
                        'show_rating': false,
                        'show_badge': true,
                        ...cardOverrides,
                      },
                    );
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: products
                          .map(
                            (product) => SizedBox(
                              width: width,
                              child: CatalogProductCard(
                                product: product,
                                fitImageRatio: true,
                                settings: cardSettings,
                                sharedStyleOverrides: cardOverrides,
                                onTap: () {
                                  final source = widget.repository;
                                  if (source is CatalogProductOpenSource) {
                                    (source as CatalogProductOpenSource)
                                        .beginProductOpen(product.id);
                                  }
                                  context.push('/product/${product.id}');
                                },
                              ),
                            ),
                          )
                          .toList(growable: false),
                    );
                  },
                ),
            ],
          );
        },
  );
}

class _ProductGallery extends StatefulWidget {
  const _ProductGallery({
    super.key,
    required this.images,
    required this.productName,
    required this.settings,
  });

  final List<CatalogImage> images;
  final String productName;
  final CmsPageComponent settings;

  @override
  State<_ProductGallery> createState() => _ProductGalleryState();
}

class _ProductGalleryState extends State<_ProductGallery> {
  int _page = 0;
  late PageController _pageController;
  ImageStream? _imageStream;
  ImageStreamListener? _imageStreamListener;
  double? _naturalAspectRatio;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _initialPage());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveNaturalAspectRatio();
  }

  int _initialPage() {
    if (widget.images.length <= 1) {
      return 0;
    }
    const int middle = 10000;
    return middle - (middle % widget.images.length);
  }

  @override
  void didUpdateWidget(_ProductGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    final imagesChanged =
        oldWidget.images.length != widget.images.length ||
        List.generate(
          widget.images.length,
          (i) => i,
        ).any((i) => oldWidget.images[i].source != widget.images[i].source);
    if (imagesChanged) {
      _page = 0;
      _pageController.dispose();
      _pageController = PageController(initialPage: _initialPage());
      _detachImageStream();
      _naturalAspectRatio = null;
      _resolveNaturalAspectRatio();
    } else if (_page >= widget.images.length) {
      _page = 0;
    }
    if (productGalleryConfiguredRatio(oldWidget.settings) !=
        productGalleryConfiguredRatio(widget.settings)) {
      _resolveNaturalAspectRatio();
    }
  }

  @override
  void dispose() {
    _detachImageStream();
    _pageController.dispose();
    super.dispose();
  }

  void _detachImageStream() {
    final ImageStream? stream = _imageStream;
    final ImageStreamListener? listener = _imageStreamListener;
    if (stream != null && listener != null) stream.removeListener(listener);
    _imageStream = null;
    _imageStreamListener = null;
  }

  void _resolveNaturalAspectRatio() {
    if (productGalleryConfiguredRatio(widget.settings) != null) {
      _detachImageStream();
      return;
    }
    if (_naturalAspectRatio != null || _imageStream != null) return;
    _detachImageStream();
    if (widget.images.isEmpty) return;
    final ImageStream stream = CachedNetworkImageProvider(
      widget.images.first.source.toString(),
    ).resolve(createLocalImageConfiguration(context));
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool synchronousCall) {
        try {
          final double width = info.image.width.toDouble();
          final double height = info.image.height.toDouble();
          if (!mounted || width <= 0 || height <= 0) return;
          final double resolved = (width / height).clamp(0.45, 2.4).toDouble();
          if (_naturalAspectRatio != resolved) {
            setState(() => _naturalAspectRatio = resolved);
          }
        } finally {
          // This listener owns a cloned handle, even though it only reads size.
          info.dispose();
          stream.removeListener(listener);
          if (identical(_imageStream, stream)) {
            _imageStream = null;
            _imageStreamListener = null;
          }
        }
      },
      onError: (Object error, StackTrace? stackTrace) {
        stream.removeListener(listener);
        if (identical(_imageStream, stream)) {
          _imageStream = null;
          _imageStreamListener = null;
        }
      },
    );
    _imageStream = stream;
    _imageStreamListener = listener;
    stream.addListener(listener);
  }

  @override
  Widget build(BuildContext context) {
    // Leave ordinary galleries flush with the header during and after loading.
    // Only a merchant's explicit offsets or padding need a layout frame.
    final gallery = _buildGallery(context);
    const spacing = [
      'margin_top',
      'margin_bottom',
      'padding_horizontal',
      'padding_vertical',
      'space_up',
      'space_down',
    ];
    if (spacing.any((key) => widget.settings.number(key, 0) > 0)) {
      return CmsElementFrame(component: widget.settings, child: gallery);
    }
    return PreviewEditRegion(
      page: 'product',
      target: widget.settings.id,
      child: gallery,
    );
  }

  Widget _buildGallery(BuildContext context) {
    if (widget.images.isEmpty) {
      return AspectRatio(
        aspectRatio: widget.settings.number('aspect_ratio', 1).clamp(0.6, 1.8),
        child: AppNetworkImageError(
          backgroundColor: _cmsColor(
            widget.settings.string('background_color', '#FFFFFF'),
            Colors.white,
          ),
          iconSize: 54,
        ),
      );
    }

    final double aspectRatio = productGalleryAspectRatio(
      widget.settings,
      _naturalAspectRatio,
    );
    final BoxFit fit = widget.settings.string('fit', 'contain') == 'cover'
        ? BoxFit.cover
        : BoxFit.contain;
    final bool enableZoom = widget.settings.boolean('enable_zoom', true);
    final Color galleryBackground = _cmsColor(
      widget.settings.string('background_color', '#FFFFFF'),
      Colors.white,
    );
    final Widget pager = AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: PageView.builder(
          physics: const ImagePageScrollPhysics(),
          scrollBehavior: const MaterialScrollBehavior().copyWith(
            dragDevices: {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.stylus,
              PointerDeviceKind.invertedStylus,
              PointerDeviceKind.trackpad,
            },
          ),
          key: ObjectKey(_pageController),
          controller: _pageController,
          itemCount: widget.images.length == 1 ? 1 : null,
          onPageChanged: (int page) =>
              setState(() => _page = page % widget.images.length),
          itemBuilder: (BuildContext context, int index) {
            final int imageIndex = index % widget.images.length;
            final CatalogImage image = widget.images[imageIndex];
            // Small cards may have loaded the compact URL instead of the
            // larger card variant. Neither replaces the original gallery URL.
            final previews = {?image.cardVariant, ?image.compactVariant}
              ..remove(image.source);
            final Widget imageWidget = AppNetworkImage(
              key: Key('product-image-$imageIndex'),
              imageUrl: image.source.toString(),
              placeholder: previews.isEmpty
                  ? null
                  : CachedProductImagePreview(
                      imageUrl: previews.first.toString(),
                      fallbackImageUrl: previews.length > 1
                          ? previews.last.toString()
                          : null,
                      fit: fit,
                      backgroundColor: galleryBackground,
                    ),
              width: double.infinity,
              height: double.infinity,
              fit: fit,
              backgroundColor: galleryBackground,
              semanticLabel: image.alt.isEmpty ? widget.productName : image.alt,
            );
            final display = enableZoom
                ? InteractiveViewer(
                    minScale: 1,
                    maxScale: 4,
                    clipBehavior: Clip.hardEdge,
                    child: RepaintBoundary(child: imageWidget),
                  )
                : imageWidget;
            return GestureDetector(
              key: Key('open-product-image-$imageIndex'),
              onTap: () =>
                  Navigator.of(context, rootNavigator: true).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => ProductImageGallery(
                        images: List.unmodifiable(widget.images),
                        productName: widget.productName,
                        initialIndex: imageIndex,
                      ),
                    ),
                  ),
              child: display,
            );
          },
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Stack(
          alignment: AlignmentDirectional.bottomCenter,
          children: <Widget>[
            ColoredBox(color: galleryBackground, child: pager),
            if (widget.images.length > 1 &&
                widget.settings.boolean('show_indicators', false))
              PositionedDirectional(
                bottom: 12,
                start: 16,
                child: Row(
                  children: List<Widget>.generate(
                    widget.images.length,
                    (int index) => Container(
                      width: index == _page ? 18 : 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: index == _page ? Colors.black87 : Colors.black26,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                ),
              ),
            if (widget.images.length > 1 &&
                widget.settings.boolean('show_counter', true))
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: _cmsColor(
                      widget.settings.string('counter_background', '#8A8585'),
                      const Color(0xFF8A8585),
                    ).withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Text(
                      '${_page + 1} / ${widget.images.length}',
                      key: const Key('product-gallery-counter'),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: _cmsColor(
                          widget.settings.string(
                            'counter_text_color',
                            '#FFFFFF',
                          ),
                          Colors.white,
                        ),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (widget.images.length > 1 &&
            widget.settings.boolean('show_thumbnails', true))
          SizedBox(
            height: 62,
            child: ListView.separated(
              padding: const EdgeInsets.only(top: 8),
              scrollDirection: Axis.horizontal,
              itemCount: widget.images.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (BuildContext context, int index) => InkWell(
                onTap: () {
                  final int current = _pageController.page?.round() ?? 0;
                  final int cycleStart =
                      current - (current % widget.images.length);
                  _pageController.animateToPage(
                    cycleStart + index,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                  );
                },
                child: AppNetworkImage(
                  imageUrl: widget.images[index].thumbnailSource.toString(),
                  decodeAtDisplaySize: true,
                  width: 54,
                  height: 54,
                  fit: BoxFit.cover,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ProductBadges extends StatelessWidget {
  const _ProductBadges({
    required this.product,
    required this.variation,
    required this.copy,
  });

  final CatalogProduct product;
  final CatalogVariation? variation;
  final _ProductCopy copy;

  @override
  Widget build(BuildContext context) {
    final bool inStock = variation?.isInStock ?? product.isInStock;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        if (product.isOnSale)
          ProductBadge(label: copy.sale, type: ProductBadgeType.offer),
        if (!inStock)
          ProductBadge(
            label: copy.outOfStock,
            type: ProductBadgeType.outOfStock,
          ),
      ],
    );
  }
}

List<ProductOptionGroup> _orderedOptions(ProductDetailController controller) {
  final groups = controller.optionGroups;
  return [
    ...groups.where((g) => g.isColor),
    ...groups.where((g) => !g.isColor),
  ];
}

CatalogSizeChart? _visibleSizeChart(
  ProductDetailController controller,
  CmsPageComponent? settings,
) {
  final chart = controller.product?.sizeChart;
  if (settings?.boolean('show_size_chart', true) == false ||
      chart == null ||
      chart.columns.isEmpty ||
      chart.rows.isEmpty) {
    return null;
  }
  return chart;
}

bool get _quickProductNavigation =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

// Preserve Material's back gesture and route semantics for this short trip.
// Other platforms retain the transition supplied by their theme.
class _SizeChartRoute extends MaterialPageRoute<String> {
  _SizeChartRoute({required super.builder});

  @override
  Duration get transitionDuration => _quickProductNavigation
      ? const Duration(milliseconds: 105)
      : super.transitionDuration;

  @override
  Duration get reverseTransitionDuration => _quickProductNavigation
      ? const Duration(milliseconds: 65)
      : super.reverseTransitionDuration;
}

class _SizeChartButton extends ConsumerWidget {
  const _SizeChartButton({
    required this.controller,
    required this.settings,
    this.group,
  });
  final ProductDetailController controller;
  final CmsPageComponent? settings;
  final ProductOptionGroup? group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config =
        ref
            .watch(cmsPageLayoutProvider('size_chart'))
            .asData
            ?.value
            .element('size_chart_content') ??
        CmsPageLayout.fallback('size_chart').element('size_chart_content');
    if (!config.enabled) return const SizedBox.shrink();
    final label = sizeChartLabel(
      settings?.string('size_chart_label', 'Size chart') ?? 'Size chart',
      _ProductCopy.of(context).arabic,
    );
    final size = group;
    // Stores without a measurement feed keep their configured size picker.
    // A supported feed with empty rows deliberately hides the guide.
    final picker = controller.product?.sizeChart == null && size != null;
    return TextButton(
      key: const Key('product-size-chart'),
      style: TextButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsetsDirectional.only(start: 4),
      ),
      onPressed: () async {
        if (picker) {
          await showModalBottomSheet<void>(
            context: context,
            useSafeArea: true,
            isScrollControlled: true,
            builder: (context) => ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .85,
              ),
              child: SizeOptionPicker(
                settings: config,
                group: size,
                selected: controller.selectedAttributes[size.key],
                onSelected: (value) {
                  controller.selectOption(size.key, value);
                  Navigator.of(context).pop();
                },
              ),
            ),
          );
          return;
        }
        final choice = await Navigator.of(context).push<String>(
          _SizeChartRoute(
            builder: (routeContext) => Consumer(
              builder: (context, ref, _) {
                if (controller.product?.hasSizeGuideRevisionFile == true &&
                    TickerMode.valuesOf(context).enabled) {
                  watchChartChanges(ref, controller.productId);
                }
                return ListenableBuilder(
                  listenable: controller,
                  builder: (_, _) {
                    final live = _visibleSizeChart(controller, settings);
                    if (live == null) {
                      // Close this route only, never pop the product behind it.
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (routeContext.mounted &&
                            ModalRoute.of(routeContext)?.isCurrent == true &&
                            _visibleSizeChart(controller, settings) == null) {
                          Navigator.of(routeContext).pop();
                        }
                      });
                      return const SizedBox.shrink();
                    }
                    final options = <ProductOptionValue>[
                      for (final current in controller.optionGroups)
                        if (current.key == size?.key)
                          for (final option in current.values)
                            if (controller.isOptionAvailable(
                              current.key,
                              option.value,
                            ))
                              option,
                    ];
                    final product = controller.product!;
                    return ProductSizeChart(
                      settings: config,
                      chart: live,
                      productName: product.name,
                      productType: [
                        for (final tag in product.tags) tag.label,
                        for (final category in product.categories)
                          category.name,
                      ].join(' '),
                      selected: controller.selectedAttributes[size?.key],
                      options: options,
                    );
                  },
                );
              },
            ),
          ),
        );
        if (context.mounted && size != null && choice != null) {
          controller.selectOption(size.key, choice);
        }
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(label, textAlign: TextAlign.end)),
          const Icon(Icons.chevron_right_rounded, size: 20),
        ],
      ),
    );
  }
}

class _ProductOptionPicker extends StatelessWidget {
  const _ProductOptionPicker({
    required this.group,
    required this.controller,
    this.settings,
  });

  final ProductOptionGroup group;
  final ProductDetailController controller;
  final CmsPageComponent? settings;

  @override
  Widget build(BuildContext context) {
    final chart = group.isSize ? _visibleSizeChart(controller, settings) : null;
    final usePicker =
        group.isSize &&
        settings?.boolean('show_size_chart', true) == true &&
        controller.product?.sizeChart == null &&
        controller.product?.hasSizeGuideService != true;
    final String? selected = controller.selectedAttributes[group.key];
    final double chipHeight =
        settings?.number('chip_height', 38).clamp(30, 56).toDouble() ?? 38;
    final BorderRadius chipRadius = BorderRadius.circular(
      settings?.number('chip_radius', 22).clamp(0, 32) ?? 22,
    );
    final Color disabledLabel = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: .38);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Expanded(
                child: Text(
                  selected == null || group.isSize
                      ? group.label
                      : '${group.label}   ${controller.selectedAttributeLabels[group.key] ?? selected}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (chart != null || usePicker)
                Flexible(
                  child: _SizeChartButton(
                    controller: controller,
                    settings: settings,
                    group: group,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 7),
          if (settings?.string('style', 'chips') == 'dropdown')
            DropdownButtonFormField<String>(
              key: Key('product-option-dropdown-${group.key}'),
              initialValue: selected,
              decoration: InputDecoration(labelText: group.label),
              items: group.values
                  .map((ProductOptionValue option) {
                    final bool available = controller.isOptionAvailable(
                      group.key,
                      option.value,
                    );
                    final label = Text(
                      option.label,
                      style: available ? null : TextStyle(color: disabledLabel),
                    );
                    return DropdownMenuItem<String>(
                      value: option.value,
                      enabled: available,
                      child: available
                          ? label
                          : UnavailableProductOption(child: label),
                    );
                  })
                  .toList(growable: false),
              onChanged: (String? value) {
                if (value != null) controller.selectOption(group.key, value);
              },
            )
          else if (ProductOptionTiles.shouldUse(
            controller,
            group,
            settings?.string('style', 'chips'),
          ))
            ProductOptionTiles(
              controller: controller,
              group: group,
              height: chipHeight,
              radius: settings?.number('chip_radius', 8).clamp(0, 32) ?? 8,
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: group.values
                  .map((ProductOptionValue option) {
                    final bool available = controller.isOptionAvailable(
                      group.key,
                      option.value,
                    );
                    final chip = ChoiceChip(
                      key: Key('product-option-${group.key}-${option.value}'),
                      label: Text(option.label),
                      labelStyle: available
                          ? null
                          : TextStyle(color: disabledLabel),
                      labelPadding: const EdgeInsets.symmetric(horizontal: 5),
                      visualDensity: const VisualDensity(
                        horizontal: -2,
                        vertical: -2,
                      ),
                      shape: RoundedRectangleBorder(borderRadius: chipRadius),
                      selected: available && selected == option.value,
                      onSelected: available
                          ? (_) =>
                                controller.selectOption(group.key, option.value)
                          : null,
                    );
                    return SizedBox(
                      height: chipHeight,
                      child: available
                          ? chip
                          : UnavailableProductOption(
                              borderRadius: chipRadius,
                              verticalInset: 6,
                              child: chip,
                            ),
                    );
                  })
                  .toList(growable: false),
            ),
        ],
      ),
    );
  }
}

class _ProductOptionsSheet extends ConsumerWidget {
  const _ProductOptionsSheet({required this.controller, required this.copy});

  final ProductDetailController controller;
  final _ProductCopy copy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref
        .watch(cmsPageLayoutProvider('product'))
        .asData
        ?.value
        .element('variations');
    return AnimatedBuilder(
      animation: controller.detailChanges,
      builder: (BuildContext context, Widget? child) {
        final bool invalidSelection =
            controller.selectionComplete &&
            controller.selectedVariation == null;
        return Padding(
          key: const Key('product-options-sheet'),
          padding: EdgeInsets.fromLTRB(
            20,
            18,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        copy.chooseOptionsTitle,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('product-options-sheet-close'),
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).closeButtonTooltip,
                      onPressed: () => Navigator.of(context).pop(false),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                for (final ProductOptionGroup group in _orderedOptions(
                  controller,
                ))
                  _ProductOptionPicker(
                    group: group,
                    controller: controller,
                    settings: settings,
                  ),
                if (showsAvailableQuantity(settings))
                  ProductAvailabilityNotice(
                    controller: controller,
                    variations: settings,
                  ),
                if (showsQuantityBelowOptions(settings)) ...<Widget>[
                  const SizedBox(height: 12),
                  ProductQuantitySelector(controller: controller),
                  const SizedBox(height: 12),
                ],
                if (invalidSelection) ...<Widget>[
                  Text(
                    copy.unavailableCombination,
                    key: const Key('product-options-sheet-error'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                FilledButton.icon(
                  key: const Key('product-options-sheet-add'),
                  onPressed: controller.canAddToCart
                      ? () => Navigator.of(context).pop(true)
                      : null,
                  icon: const Icon(Icons.shopping_bag_outlined),
                  label: Text(copy.addToCart),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DetailsSection extends StatelessWidget {
  const _DetailsSection({
    required this.product,
    required this.copy,
    required this.settings,
  });

  final CatalogProduct product;
  final _ProductCopy copy;
  final CmsPageComponent settings;

  @override
  Widget build(BuildContext context) {
    final String description = _plainText(product.description);
    final bool showDescription = settings.boolean('show_description', true);
    final bool showAttributes = settings.boolean('show_attributes', true);
    final List<CatalogProductAttribute> detailAttributes = product.attributes
        .where((CatalogProductAttribute attribute) => !attribute.hasVariations)
        .toList(growable: false);
    if ((!showDescription || description.isEmpty) &&
        (!showAttributes || detailAttributes.isEmpty)) {
      return const SizedBox.shrink();
    }
    final List<Widget> content = <Widget>[
      if (showDescription && description.isNotEmpty)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(description, style: const TextStyle(height: 1.6)),
        ),
      if (showAttributes && detailAttributes.isNotEmpty) ...<Widget>[
        if (showDescription && description.isNotEmpty)
          const Divider(height: 24),
        for (final CatalogProductAttribute attribute in detailAttributes)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: <Widget>[
                Expanded(child: Text(attribute.name)),
                Flexible(
                  child: Text(
                    attribute.terms
                        .map((CatalogAttributeTerm term) => term.name)
                        .join('، '),
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
      ],
    ];
    if (!settings.boolean('accordion', true)) {
      return Column(
        key: const Key('product-description-section'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            settings.string('details_label', copy.description),
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          ...content,
        ],
      );
    }
    return ExpansionTile(
      key: const Key('product-description-section'),
      expansionAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 70),
        reverseDuration: Duration(milliseconds: 70),
      ),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 12),
      initiallyExpanded: true,
      title: Text(
        settings.string('details_label', copy.description),
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      children: content,
    );
  }
}

class _ProductMetadata extends StatelessWidget {
  const _ProductMetadata({
    required this.product,
    required this.copy,
    required this.showBrand,
    required this.showTags,
    required this.sku,
    required this.ean,
    required this.parentFallback,
  });

  final CatalogProduct product;
  final _ProductCopy copy;
  final bool showBrand;
  final bool showTags;
  final String sku;
  final String ean;
  final bool parentFallback;

  Widget _catalogLink(
    BuildContext context, {
    required String taxonomy,
    required int id,
    required String name,
    required Widget child,
  }) {
    return Semantics(
      link: true,
      child: InkWell(
        key: ValueKey('product-$taxonomy-$id'),
        onTap: () => context.push(
          Uri(
            path: '/$taxonomy/$id',
            queryParameters: {'name': name},
          ).toString(),
        ),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    const labelStyle = TextStyle(fontWeight: FontWeight.w800);
    final valueStyle = labelStyle.copyWith(color: colors.primary);
    final canBrowseTaxonomies =
        AppConfig.commercePlatform == CommercePlatform.wooCommerce;

    String oneLine(String text) =>
        text.replaceAll(RegExp(r'[\r\n\u0085\u2028\u2029]+'), ' ').trim();

    Widget text(String content, {Key? key, TextStyle? style}) =>
        Text(content, key: key, style: style, maxLines: 1, softWrap: false);

    // Measure each caption with its complete value, including every link.
    // Scale only when the content cannot fit at the preferred font size.
    Widget fit(Widget child) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: child,
    );

    Widget? taxonomyCell(
      String key,
      String label,
      String taxonomy,
      Iterable<({int id, String name})> entries,
    ) {
      final links = <Widget>[];
      for (final entry in entries) {
        final name = oneLine(entry.name);
        if (name.isEmpty) continue;
        final value = Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: text(name, style: valueStyle),
        );
        links.add(
          !canBrowseTaxonomies || entry.id <= 0
              ? value
              : _catalogLink(
                  context,
                  taxonomy: taxonomy,
                  id: entry.id,
                  name: entry.name,
                  child: value,
                ),
        );
      }
      if (links.isEmpty) return null;
      return Padding(
        key: Key(key),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: fit(
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              text('$label:', style: labelStyle),
              ...links,
            ],
          ),
        ),
      );
    }

    final taxonomy = <Widget>[
      if (showBrand)
        ?taxonomyCell(
          'product-brand-section',
          copy.brand,
          'brand',
          product.brands.map((b) => (id: b.id, name: _plainText(b.name))),
        ),
      if (showTags)
        ?taxonomyCell(
          'product-tags-section',
          copy.productType,
          'tag',
          product.tags.map((t) => (id: t.id, name: t.label)),
        ),
    ];
    final barcodeLabel = copy.barcodeLabel(ean, parentFallback: parentFallback);
    final codes = <Widget>[
      if (sku.isNotEmpty)
        fit(
          text('${copy.sku}: ${oneLine(sku)}', key: const Key('product-sku')),
        ),
      if (ean.isNotEmpty)
        fit(
          text('$barcodeLabel: ${oneLine(ean)}', key: const Key('product-ean')),
        ),
    ];

    final inset = taxonomy.isEmpty ? 0.0 : 14.0;
    TableRow row(List<Widget> items, {bool panel = false}) => TableRow(
      decoration: panel
          ? BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            )
          : null,
      children: [
        for (final (index, item) in items.indexed)
          Padding(
            padding: EdgeInsetsDirectional.only(
              top: !panel && taxonomy.isNotEmpty ? 8 : 0,
              start: index == 0 ? inset : 0,
              end: index == items.length - 1 ? inset : 24,
            ),
            child: item,
          ),
      ],
    );

    Widget table(List<TableRow> rows) => Table(
      columnWidths: rows.first.children.length == 2
          ? const {
              0: MinColumnWidth(
                IntrinsicColumnWidth(),
                FractionColumnWidth(.5),
              ),
            }
          : null,
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: rows,
    );

    // Full pairs share their column starts. A lone value always gets the
    // entire row, even when it was the second item in the original pair.
    final rows = [
      if (taxonomy.isNotEmpty) row(taxonomy, panel: true),
      if (codes.isNotEmpty) row(codes),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    if (rows.length == 1 || taxonomy.length == codes.length) return table(rows);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in rows) table([item]),
      ],
    );
  }
}

class _PurchaseBar extends StatelessWidget {
  const _PurchaseBar({
    required this.controller,
    required this.footer,
    required this.hasCartConnection,
    required this.quantityBelowOptions,
    required this.copy,
    required this.onPressed,
    required this.onShare,
    required this.onLike,
    required this.isLiked,
  });

  final ProductDetailController controller;
  final CmsPageComponent footer;
  final bool hasCartConnection;
  final bool quantityBelowOptions;
  final _ProductCopy copy;
  final VoidCallback onPressed;
  final VoidCallback? onShare;
  final VoidCallback? onLike;
  final bool isLiked;

  @override
  Widget build(BuildContext context) {
    final CatalogProduct product = controller.product!;
    String? reason;
    if (!hasCartConnection) {
      reason = copy.cartNotConnected;
    } else if (!product.hasVariations && !product.isInStock) {
      reason = copy.outOfStock;
    } else if (!product.hasVariations && !product.isPurchasable) {
      reason = copy.notPurchasable;
    }

    if (!footer.enabled) {
      return const SizedBox.shrink();
    }
    final Color background = _cmsColor(
      footer.string('background_color', '#FFFFFF'),
      Theme.of(context).colorScheme.surface,
    );
    final Color buttonColor = _cmsColor(
      footer.string('button_color', '#1F2933'),
      Theme.of(context).colorScheme.primary,
    );
    final Color buttonText = _cmsColor(
      footer.string('button_text_color', '#FFFFFF'),
      Colors.white,
    );
    final Color buttonBorderColor = _cmsColor(
      footer.string('button_border_color', '#1F2933'),
      buttonColor,
    );
    final double configuredFooterHeight = footer
        .number('height', 64)
        .clamp(48, 100)
        .toDouble();
    final double footerIconSize = footer
        .number('icon_size', 24)
        .clamp(14, 40)
        .toDouble();
    // Match the navigation footer's icon frame and label spacing.
    final double footerIconBoxSize = (footerIconSize + 4)
        .clamp(28, 48)
        .toDouble();
    final double footerLabelSize = footer
        .number('label_size', 11)
        .clamp(8, 20)
        .toDouble();
    final double footerIconLabelGap = footer
        .number('icon_label_gap', 2)
        .clamp(0, 12)
        .toDouble();
    final footerLayout = footer.json('layout_json');
    final rawRows = footerLayout['rows'];
    final placements = <(String, double, int)>[];
    final seen = <String>{};
    if (rawRows is List) {
      for (final indexed in rawRows.take(3).indexed) {
        final row = indexed.$2;
        if (row is! Map || row['columns'] is! List) continue;
        final columns = row['columns'] as List;
        for (final column in columns.take(6)) {
          if (column is! Map) continue;
          final parsed = double.tryParse('${column['width']}');
          final width = parsed != null && parsed.isFinite && parsed > 0
              ? parsed
              : 100 / columns.length;
          final items = column['items'] is List
              ? (column['items'] as List)
                    .map((item) => '$item')
                    .where(
                      (id) =>
                          ['share', 'like', 'add_to_cart'].contains(id) &&
                          seen.add(id),
                    )
                    .toList()
              : <String>[];
          if (items.isEmpty) {
            placements.add(('', width, indexed.$1));
          } else {
            placements.addAll(
              items.map((id) => (id, width / items.length, indexed.$1)),
            );
          }
        }
      }
    }
    if (placements.isEmpty) {
      final legacy = footerLayout['items'];
      final items = legacy is List
          ? legacy.map((item) => '$item').toSet().toList()
          : ['share', 'like', 'add_to_cart'];
      placements.addAll(items.map((id) => (id, 100 / items.length, 0)));
    }
    final configuredButtonWidth = footer
        .number('button_width_percent', 58)
        .clamp(20, 95)
        .toDouble();
    final addPlacement = placements
        .where((p) => p.$1 == 'add_to_cart')
        .firstOrNull;
    final actionRowWidth = placements
        .where((p) => p.$3 == addPlacement?.$3)
        .fold<double>(0, (total, p) => total + p.$2);
    final addToCartColumnWidth = addPlacement != null && actionRowWidth > 0
        ? addPlacement.$2 / actionRowWidth * 100
        : configuredButtonWidth;
    // The composer owns column widths. Button sizing can only shrink inside
    // its column, never steal space from neighbouring actions.
    final effectivePlacements = placements;
    final buttonWidthFactor = (configuredButtonWidth / addToCartColumnWidth)
        .clamp(0, 1)
        .toDouble();
    final String buttonStyle = footer.string('button_style', 'filled');
    final double configuredButtonHeight = footer
        .number('button_height', 52)
        .clamp(36, 80);
    // A configured product action must never be silently squeezed back to the
    // category footer height. Grow the product footer when the button is taller.
    final rowIds = placements.map((p) => p.$3).toSet();
    final iconHeight =
        footerIconBoxSize +
        (footer.boolean('show_labels', true)
            ? footerIconLabelGap +
                  MediaQuery.textScalerOf(context).scale(footerLabelSize) * 1.6
            : 0) +
        8;
    final minimumRowHeight = configuredButtonHeight > iconHeight
        ? configuredButtonHeight
        : iconHeight;
    final minimumFooterHeight = minimumRowHeight * rowIds.length;
    final footerHeight = configuredFooterHeight > minimumFooterHeight
        ? configuredFooterHeight
        : minimumFooterHeight;
    final double buttonHeight = configuredButtonHeight;
    final String buttonShape = footer.string('button_shape', 'custom');
    final double buttonRadius = switch (buttonShape) {
      'rectangle' => 0,
      'rounded' => 12,
      'pill' => buttonHeight / 2,
      _ => footer.number('button_radius', 28).clamp(0, 40),
    };
    final double configuredBorderWidth = footer
        .number('button_border_width', 0)
        .clamp(0, 6);
    final double buttonBorderWidth =
        buttonStyle == 'outline' && configuredBorderWidth < 1
        ? 1
        : configuredBorderWidth;
    final Color buttonBackground = switch (buttonStyle) {
      'outline' => Colors.transparent,
      'soft' => buttonColor.withValues(alpha: 0.14),
      _ => buttonColor,
    };
    final bool awaitingProductOptions =
        !usesHostedOdooCart297 &&
        product.hasVariations &&
        !controller.canAddToCart;
    final Color purchaseButtonBackground = awaitingProductOptions
        ? buttonBackground.withValues(alpha: buttonBackground.a * 0.48)
        : buttonBackground;
    final bool purchaseFlowAvailable =
        product.hasVariations ||
        (hasCartConnection && product.isPurchasable && product.isInStock);
    final bool showButtonIcon = footer.boolean('show_button_icon', true);
    final ButtonStyle purchaseButtonStyle = FilledButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      minimumSize: Size.zero,
      backgroundColor: purchaseButtonBackground,
      foregroundColor: buttonText,
      disabledBackgroundColor: purchaseButtonBackground.withValues(alpha: 0.42),
      disabledForegroundColor: buttonText.withValues(alpha: 0.62),
      textStyle: TextStyle(
        fontSize: usesHostedOdooCart297
            ? footerLabelSize
            : footerLabelSize * 1.10,
        fontWeight: FontWeight.w600,
      ),
      side: BorderSide(color: buttonBorderColor, width: buttonBorderWidth),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(buttonRadius),
      ),
    );
    final VoidCallback? purchaseOnPressed = purchaseFlowAvailable
        ? controller.isAdding
              ? () {}
              : onPressed
        : null;
    final Widget purchaseLabel = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        controller.isAdding
            ? copy.adding
            : usesHostedOdooCart297
            ? (copy.arabic ? 'متابعة في المتجر' : 'Continue on store')
            : cmsFooterLabel(
                footer.string('add_to_cart_label', ''),
                copy.addToCart,
                const ['Add to bag', 'Add to cart', 'أضف إلى السلة'],
              ),
        maxLines: 1,
        softWrap: false,
      ),
    );
    final footerItems = <(String, double, Widget, int)>[];
    for (final (String item, double width, int row) in effectivePlacements) {
      final double effectiveWidth = width;
      Widget? child;
      if (item == 'share') {
        child = _FooterAction(
          id: 'share',
          icon: _footerActionIcon(
            'share',
            footer.string('share_icon_variant', 'upload'),
            false,
          ),
          label: footer.boolean('show_labels', true)
              ? cmsFooterLabel(
                  footer.string('share_label', ''),
                  copy.share,
                  const ['Share', 'مشاركة'],
                )
              : '',
          color: _cmsColor(
            footer.string('share_color', '#1F2933'),
            Colors.black87,
          ),
          size: footerIconSize,
          iconBoxSize: footerIconBoxSize,
          style: footer.string('share_icon_style', 'outline'),
          labelSize: footerLabelSize,
          iconLabelGap: footerIconLabelGap,
          onPressed: onShare,
        );
      } else if (item == 'like') {
        child = _FooterAction(
          id: 'like',
          iconKey: const Key('product-wishlist-button'),
          icon: _footerActionIcon(
            'like',
            footer.string('like_icon_variant', 'heart'),
            isLiked,
          ),
          label: footer.boolean('show_labels', true)
              ? cmsFooterLabel(
                  footer.string('like_label', ''),
                  copy.arabic ? 'المفضلة' : 'Wishlist',
                  const ['Like', 'Wishlist', 'المفضلة'],
                )
              : '',
          color: isLiked
              ? Colors.red
              : _cmsColor(
                  footer.string('like_color', '#1F2933'),
                  Colors.black87,
                ),
          size: footerIconSize,
          iconBoxSize: footerIconBoxSize,
          style: footer.string('like_icon_style', 'outline'),
          labelSize: footerLabelSize,
          iconLabelGap: footerIconLabelGap,
          onPressed: onLike,
        );
      } else if (item == 'add_to_cart') {
        child = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Align(
            alignment: Alignment.center,
            child: FractionallySizedBox(
              widthFactor: buttonWidthFactor,
              child: SizedBox(
                key: const Key('product-add-to-cart-size'),
                width: double.infinity,
                height: buttonHeight,
                child: controller.isAdding
                    ? FilledButton(
                        key: const Key('add-to-cart-button'),
                        style: purchaseButtonStyle,
                        onPressed: purchaseOnPressed,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final double labelInset = (constraints.maxWidth / 5)
                                .clamp(0.0, footerIconSize + 6)
                                .toDouble();
                            final double indicatorSize = labelInset
                                .clamp(0.0, footerIconSize)
                                .clamp(0.0, constraints.maxHeight)
                                .toDouble();
                            return Stack(
                              fit: StackFit.expand,
                              children: [
                                Padding(
                                  // Reserve equal space so the label, not the
                                  // indicator-plus-label group, is centered.
                                  padding: EdgeInsets.symmetric(
                                    horizontal: labelInset,
                                  ),
                                  child: Center(child: purchaseLabel),
                                ),
                                if (indicatorSize > 0)
                                  Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: SizedBox.square(
                                      dimension: indicatorSize,
                                      child: CircularProgressIndicator(
                                        color: buttonText,
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      )
                    : showButtonIcon
                    ? FilledButton.icon(
                        key: const Key('add-to-cart-button'),
                        style: purchaseButtonStyle,
                        onPressed: purchaseOnPressed,
                        icon: Icon(
                          Icons.shopping_bag_outlined,
                          size: footerIconSize,
                        ),
                        label: purchaseLabel,
                      )
                    : FilledButton(
                        key: const Key('add-to-cart-button'),
                        style: purchaseButtonStyle,
                        onPressed: purchaseOnPressed,
                        child: purchaseLabel,
                      ),
              ),
            ),
          ),
        );
      }
      if (effectiveWidth > 0) {
        footerItems.add((
          item,
          effectiveWidth,
          child ?? const SizedBox.shrink(),
          row,
        ));
      }
    }
    return Material(
      elevation: footer.string('shadow', 'subtle') == 'none'
          ? 0
          : footer.string('shadow', 'subtle') == 'strong'
          ? 18
          : 8,
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(footer.number('top_radius', 0)),
        ),
        side: BorderSide(
          color: _cmsColor(
            footer.string('border_color', '#E2E6E4'),
            Colors.transparent,
          ),
          width: footer.number('border_width', 1),
        ),
      ),
      child: SafeArea(
        top: false,
        bottom: !AppConfig.isCmsPreview || footer.boolean('safe_area', true),
        minimum: EdgeInsets.fromLTRB(
          MediaQuery.sizeOf(context).width *
                  footer.number('side_spacing_percent', 5).clamp(0, 25) /
                  100 +
              footer.number('horizontal_padding', 0).clamp(0, 32),
          footer.number('margin_top', 0).clamp(0, 80) +
              footer.number('space_up', 0).clamp(0, 80) +
              3,
          MediaQuery.sizeOf(context).width *
                  footer.number('side_spacing_percent', 5).clamp(0, 25) /
                  100 +
              footer.number('horizontal_padding', 0).clamp(0, 32),
          footer.number('margin_bottom', 0).clamp(0, 80) +
              footer.number('space_down', 0).clamp(0, 80) +
              3,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (controller.addError != null &&
                !awaitingProductOptions) ...<Widget>[
              Text(
                controller.addError!,
                key: const Key('add-to-cart-error'),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
            ] else if (reason != null) ...<Widget>[
              Text(
                reason,
                key: const Key('add-to-cart-disabled-reason'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (footer.boolean('show_price', false))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  (controller.displayedPrice ?? product.prices).displayAmount(
                    (controller.displayedPrice ?? product.prices).priceMinor,
                  ),
                  key: const Key('product-footer-price'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            if (!usesHostedOdooCart297 &&
                !quantityBelowOptions &&
                footer.boolean('show_quantity', false))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: ProductQuantitySelector(controller: controller),
              ),
            SizedBox(
              key: const Key('product-footer-size'),
              height: footerHeight,
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final double availableWidth = constraints.maxWidth;
                  return Column(
                    children: [
                      for (final row in rowIds)
                        Expanded(
                          child: Row(
                            key: Key('product-footer-row-$row'),
                            children: [
                              for (final placement in footerItems.where(
                                (p) => p.$4 == row,
                              ))
                                SizedBox(
                                  key: placement.$1.isEmpty
                                      ? null
                                      : Key(
                                          'product-footer-column-${placement.$1}',
                                        ),
                                  width:
                                      availableWidth *
                                      placement.$2 /
                                      footerItems
                                          .where((p) => p.$4 == row)
                                          .fold<double>(
                                            0,
                                            (sum, p) => sum + p.$2,
                                          ),
                                  child: placement.$3,
                                ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FooterAction extends StatelessWidget {
  const _FooterAction({
    required this.id,
    required this.icon,
    required this.label,
    required this.color,
    required this.size,
    required this.iconBoxSize,
    required this.style,
    required this.labelSize,
    required this.iconLabelGap,
    required this.onPressed,
    this.iconKey,
  });

  final String id;
  final Key? iconKey;
  final IconData icon;
  final String label;
  final Color color;
  final double size;
  final double iconBoxSize;
  final String style;
  final double labelSize;
  final double iconLabelGap;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final bool decorated = style == 'filled' || style == 'circle';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          SizedBox.square(
            key: Key('product-footer-icon-box-$id'),
            dimension: iconBoxSize,
            child: IconButton(
              key: iconKey,
              onPressed: onPressed,
              color: decorated ? Colors.white : color,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              style: IconButton.styleFrom(
                backgroundColor: decorated ? color : Colors.transparent,
                shape: style == 'circle'
                    ? const CircleBorder()
                    : RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
              ),
              icon: Icon(icon, size: size),
            ),
          ),
          if (label.isNotEmpty) ...<Widget>[
            SizedBox(
              key: Key('product-footer-icon-label-gap-$id'),
              height: iconLabelGap,
            ),
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(labelSize) * 1.6,
              child: Center(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: labelSize,
                    height: 1.3,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

IconData _footerActionIcon(String type, String variant, bool selected) =>
    switch (type) {
      'share' =>
        variant == 'send'
            ? Icons.send_outlined
            : variant == 'share'
            ? Icons.share_outlined
            : Icons.ios_share_outlined,
      'like' =>
        variant == 'bookmark'
            ? (selected ? Icons.bookmark : Icons.bookmark_border)
            : selected
            ? Icons.favorite_rounded
            : Icons.favorite_border_rounded,
      _ => Icons.circle_outlined,
    };
Color _cmsColor(String value, Color fallback) {
  final hex = value.replaceFirst('#', '');
  return RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(hex)
      ? Color(int.parse('FF$hex', radix: 16))
      : fallback;
}

class _ProductLoading extends StatelessWidget {
  const _ProductLoading({required this.copy});

  final _ProductCopy copy;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const CircularProgressIndicator(),
          const SizedBox(height: 14),
          Text(copy.loading),
        ],
      ),
    );
  }
}

class _ProductEmpty extends StatelessWidget {
  const _ProductEmpty({required this.copy});

  final _ProductCopy copy;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.inventory_2_outlined, size: 56),
            const SizedBox(height: 14),
            Text(copy.notFound, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _ProductFailure extends StatelessWidget {
  const _ProductFailure({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.cloud_off_outlined,
              size: 56,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 14),
            Text(
              message,
              key: const Key('product-load-error'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            FilledButton.tonal(
              key: const Key('product-retry-button'),
              onPressed: onRetry,
              child: Text(retryLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductShareSheet extends StatelessWidget {
  const _ProductShareSheet({required this.product});

  final CatalogProduct product;

  String get _link => product.permalink.toString();
  String get _message => '${product.name}\n$_link';

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Material(
      key: const Key('product-share-sheet'),
      color: colors.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                IconButton(
                  key: const Key('product-share-close'),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
                const Expanded(
                  child: Text(
                    'شارك المنتج مع أصدقائك',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                if (product.primaryImage != null)
                  AppNetworkImage(
                    imageUrl: product.primaryImage!.source.toString(),
                    width: 76,
                    height: 92,
                    fit: BoxFit.contain,
                    borderRadius: BorderRadius.circular(10),
                  )
                else
                  Container(
                    width: 76,
                    height: 92,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.image_outlined),
                  ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    product.name,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Divider(height: 1),
            ),
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: <Widget>[
                _ShareAction(
                  key: const Key('share-facebook'),
                  label: 'Facebook',
                  icon: const Icon(Icons.facebook_rounded),
                  color: const Color(0xFF1877F2),
                  onTap: () async {
                    await Share.share(_message, subject: product.name);
                  },
                ),
                _ShareAction(
                  key: const Key('share-whatsapp'),
                  label: 'WhatsApp',
                  icon: const _WhatsAppMark(),
                  color: const Color(0xFF25D366),
                  onTap: () => _open(
                    Uri.parse(
                      'whatsapp://send?text=${Uri.encodeComponent(_message)}',
                    ),
                  ),
                ),
                _ShareAction(
                  key: const Key('share-messenger'),
                  label: 'Messenger',
                  icon: const _MessengerMark(),
                  color: const Color(0xFF8A3FFC),
                  onTap: () async {
                    await Share.share(_message, subject: product.name);
                  },
                ),
                _ShareAction(
                  key: const Key('share-copy-link'),
                  label: 'نسخ الرابط',
                  icon: const Icon(Icons.link_rounded),
                  color: const Color(0xFFF1F2F3),
                  foregroundColor: colors.onSurface,
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: _link));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تم نسخ رابط المنتج')),
                    );
                  },
                ),
                _ShareAction(
                  key: const Key('share-more'),
                  label: 'المزيد',
                  icon: const Icon(Icons.more_horiz_rounded),
                  color: const Color(0xFFF1F2F3),
                  foregroundColor: colors.onSurface,
                  onTap: () async {
                    await Share.share(_message, subject: product.name);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _open(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // The dedicated app may not be installed.
    }
    await Share.share(_message, subject: product.name);
  }
}

class _ShareAction extends StatelessWidget {
  const _ShareAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.foregroundColor = Colors.white,
    super.key,
  });

  final String label;
  final Widget icon;
  final Color color;
  final Color foregroundColor;
  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 74,
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: <Widget>[
            CircleAvatar(
              key: const Key('share-action-circle'),
              radius: 27,
              backgroundColor: color,
              foregroundColor: foregroundColor,
              child: IconTheme(
                data: IconThemeData(color: foregroundColor, size: 29),
                child: SizedBox.square(dimension: 29, child: icon),
              ),
            ),
            const SizedBox(height: 7),
            Text(label, textAlign: TextAlign.center, maxLines: 1),
          ],
        ),
      ),
    ),
  );
}

class _WhatsAppMark extends StatelessWidget {
  const _WhatsAppMark();

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const _WhatsAppMarkPainter(),
    size: const Size.square(29),
  );
}

class _WhatsAppMarkPainter extends CustomPainter {
  const _WhatsAppMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Paint stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.25
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final Rect bubble = Rect.fromLTWH(3.5, 2.5, 22, 22);
    canvas.drawOval(bubble, stroke);
    canvas.drawPath(
      Path()
        ..moveTo(7.4, 21.2)
        ..lineTo(5.2, 27)
        ..lineTo(11.2, 24.5),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(10.1, 8.1)
        ..cubicTo(9.2, 10.8, 11.5, 15.8, 16.7, 18.6)
        ..cubicTo(18.4, 19.5, 20.1, 18.2, 20.8, 16.8)
        ..lineTo(17.3, 14.8)
        ..lineTo(15.7, 16.1)
        ..cubicTo(13.6, 14.9, 12.3, 13.5, 11.4, 11.4)
        ..lineTo(12.7, 9.8)
        ..close(),
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MessengerMark extends StatelessWidget {
  const _MessengerMark();

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const _MessengerMarkPainter(),
    size: const Size.square(29),
  );
}

class _MessengerMarkPainter extends CustomPainter {
  const _MessengerMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Paint stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.25
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(14.5, 3)
        ..cubicTo(7.9, 3, 3, 7.6, 3, 13.7)
        ..cubicTo(3, 17.3, 4.8, 20.4, 7.8, 22.3)
        ..lineTo(7.8, 27)
        ..lineTo(12.1, 24.5)
        ..cubicTo(12.9, 24.6, 13.7, 24.7, 14.5, 24.7)
        ..cubicTo(21.1, 24.7, 26, 20.1, 26, 13.7)
        ..cubicTo(26, 7.6, 21.1, 3, 14.5, 3)
        ..close(),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(7.6, 17.2)
        ..lineTo(12.5, 12)
        ..lineTo(16.1, 14.7)
        ..lineTo(21.4, 9.9)
        ..lineTo(16.6, 16.5)
        ..lineTo(12.8, 13.8)
        ..close(),
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

String _plainText(String source) {
  return source
      .replaceAll(
        RegExp(r'<(script|style)[^>]*>[\s\S]*?</\1>', caseSensitive: false),
        ' ',
      )
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</p\s*>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#039;', "'")
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\n\s*\n+'), '\n')
      .trim();
}

class _ProductCopy {
  const _ProductCopy._({required this.arabic});

  final bool arabic;

  static _ProductCopy of(BuildContext context) => _ProductCopy._(
    arabic: Localizations.localeOf(context).languageCode.toLowerCase() == 'ar',
  );

  String get share => arabic ? 'مشاركة' : 'Share';
  String get save => arabic ? 'حفظ' : 'Save';
  String get sku => arabic ? 'رمز المنتج' : 'SKU';
  String get color => arabic ? 'اللون' : 'Color';

  String barcodeLabel(String code, {required bool parentFallback}) {
    final isGtin = RegExp(r'^(?:[0-9]{8}|[0-9]{12,14})$').hasMatch(code);
    if (parentFallback) {
      return isGtin
          ? (arabic ? 'باركود المنتج (EAN)' : 'Product EAN')
          : (arabic ? 'باركود المنتج' : 'Product barcode');
    }
    return isGtin
        ? (arabic ? 'الباركود (EAN)' : 'EAN')
        : (arabic ? 'الباركود' : 'Barcode');
  }

  String get sale => arabic ? 'خصم' : 'Sale';
  String get inStock => arabic ? 'متوفر' : 'In stock';
  String get outOfStock => arabic ? 'غير متوفر' : 'Out of stock';
  String get choose => arabic ? 'اختر' : 'Choose';
  String get description => arabic ? 'تفاصيل المنتج' : 'Product details';
  String get brand => arabic ? 'العلامة التجارية' : 'Brand';
  String get productType => arabic ? 'نوع المنتج' : 'Product type';
  String get relatedProducts => arabic ? 'منتجات مشابهة' : 'Related products';
  String get addToCart => arabic ? 'أضف إلى السلة' : 'Add to cart';
  String get adding => arabic ? 'جارٍ الإضافة…' : 'Adding…';
  String get cartNotConnected => arabic
      ? 'ربط السلة غير متاح في هذه النسخة بعد.'
      : 'Cart connection is not available in this build yet.';
  String get chooseOptionsTitle =>
      arabic ? 'اختر خيارات المنتج' : 'Choose product options';
  String get unavailableCombination =>
      arabic ? 'هذه المجموعة غير متوفرة.' : 'This combination is unavailable.';
  String get notPurchasable => arabic
      ? 'هذا المنتج غير متاح للشراء حالياً.'
      : 'This product cannot be purchased right now.';
  String get loading => arabic ? 'جارٍ تحميل المنتج…' : 'Loading product…';
  String get notFound =>
      arabic ? 'لم يتم العثور على المنتج.' : 'Product not found.';
  String get loadFailure => arabic
      ? 'تعذر تحميل المنتج. حاول مرة أخرى.'
      : 'Unable to load this product. Please try again.';
  String get retry => arabic ? 'إعادة المحاولة' : 'Retry';

  String reviewCount(int count) =>
      arabic ? '($count مراجعة)' : '($count reviews)';
}
