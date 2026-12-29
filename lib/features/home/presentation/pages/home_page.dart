import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart'
    show RenderAbstractViewport, ScrollCacheExtent, ScrollDirection;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/core/app_design/application_identity_provider58.dart';
import 'package:mobishop_store_app/core/app_design/app_design_providers58.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/core/live_updates/native_live_updates_host.dart';
import 'package:mobishop_store_app/core/network/public_catalog_cache.dart';
import 'package:mobishop_store_app/features/cart/presentation/controllers/cart_controller.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/shared/widgets/common/store_offers.dart';
import 'package:mobishop_store_app/features/catalog/data/models/catalog_image_model.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/home/data/repositories/home_repository_impl.dart';
import 'package:mobishop_store_app/features/home/data/home_read_session.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_layout.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_renderer.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart'
    show HeroSliderBlockWidget;
import 'package:mobishop_store_app/features/search/presentation/catalog_search_launcher.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_preview_layout_bridge.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/preview_focus_frame.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/cms_page_chrome.dart';
import 'package:mobishop_store_app/core/push/app_page_link.dart';

// Keep the opening check across route rebuilds, locale changes and visits to
// the cart. A fresh app session has a new ProviderScope.
final _checkedLaunchStores = Provider<Set<String>>((_) => {});

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  late final ScrollController _scrollController;
  StreamSubscription<double>? _previewScrollSubscription;
  StreamSubscription<String>? _previewFocusSubscription;
  int _focusRequest = 0;
  final Map<String, GlobalKey> _blockKeys = <String, GlobalKey>{};
  List<HomeBlock> _visibleBlocks = const <HomeBlock>[];
  HomeCatalogViewport? _currentCatalogViewport;
  bool _browseAhead = false;
  Timer? _promotionTimer;
  AppLifecycleListener? _shortcutResume;
  AppLifecycleListener? _offerResume;
  Timer? _openingTimer;
  ProviderSubscription<AsyncValue<CartViewState>>? _openingCart;
  bool _openingChecked = false;
  bool _allowBanner = false;

  // Only the leading, fully visible shortcut strip and one later on-screen
  // promotion qualify. Rebuilding Home or rotating more slides cannot refill
  // either slot. A new catalog revision still invalidates unused responses.
  void _prepareThumbnails(
    HomeBlock block,
    List<dynamic> rows, {
    bool allowFirstLayout = false,
  }) {
    if (!mounted ||
        !_visibleBlocks.contains(block) ||
        _visiblePromotion(block, allowFirstLayout: allowFirstLayout) == null) {
      return;
    }
    // Follow exactly the card model's advertised small variant. Never
    // prefetch an original, arbitrary host, external query or full gallery.
    final urls = <String>{};
    for (final row in rows.take(2)) {
      if (row is! Map) continue;
      final images = row['images'];
      if (images is! List || images.isEmpty) continue;
      final uri = CatalogImageModel.tryParse(images.first)?.compactVariant;
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host != 'kidiastore.com' ||
          uri.userInfo.isNotEmpty ||
          uri.hasPort ||
          uri.hasQuery ||
          uri.hasFragment ||
          !uri.path.startsWith('/wp-content/uploads/') ||
          !RegExp(
            r'\.(jpg|jpeg|webp)$',
            caseSensitive: false,
          ).hasMatch(uri.path)) {
        continue;
      }
      urls.add(uri.toString());
    }
    if (urls.isNotEmpty) ref.read(homeImagePrefetchProvider).add(urls);
  }

  Future<void> _prepareShortcut([int retries = 6]) async {
    if (!mounted) return;
    if (AppConfig.isTestBuild) debugPrint('HomeTiming shortcut_check');
    final first = _visibleBlocks.firstOrNull;
    if (first is! QuickLinksBlock ||
        first.autoPlay ||
        first.items.isEmpty ||
        first.items.length > first.columns) {
      return;
    }
    final action = first.items.first.action;
    if (action == null || action.type != 'category') return;
    final id = int.tryParse(action.value.trim());
    if (id == null || id <= 0) return;
    // A first-install permission sheet can cover the only scheduled check.
    // Retry once it closes, but never start work if Home went off screen.
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.inactive) {
      _shortcutResume ??= AppLifecycleListener(
        onStateChange: (state) {
          if (state == AppLifecycleState.inactive) return;
          _shortcutResume?.dispose();
          _shortcutResume = null;
          if (mounted && state == AppLifecycleState.resumed) {
            _promotionTimer = Timer(
              const Duration(milliseconds: 250),
              () => _prepareShortcut(retries),
            );
          }
        },
      );
      return;
    }
    // A pending viewport read or a temporary overlay may settle without
    // another Home rebuild. Recheck only while still at the visible top.
    // Never retry an actual request, or race the initial stock check.
    void defer(String reason) {
      if (AppConfig.isTestBuild) {
        debugPrint('HomeTiming shortcut_wait_$reason $retries');
      }
      if (retries > 0 &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          (!_scrollController.hasClients || _scrollController.offset == 0)) {
        // A modal can outlive the first frame. Retry the visibility check,
        // never the request. _visiblePromotion still rejects covered pages.
        _promotionTimer = Timer(
          // Layout can finish just after the first frame. A quick first
          // recheck avoids holding a visible link behind a full backoff.
          Duration(
            milliseconds: reason == 'viewport' && retries == 6 ? 80 : 350,
          ),
          () => _prepareShortcut(retries - 1),
        );
      }
    }

    if (ref.exists(nativeStoreLiveUpdatesProvider) &&
        ref.read(nativeStoreLiveUpdatesProvider).isReconciling) {
      defer('revision');
      return;
    }
    final locale = Localizations.localeOf(context).toLanguageTag();
    final home = ref.read(homeLayoutProvider(locale));
    final opening = home.isLoading && !home.hasValue;
    if ((!opening &&
            (home.isLoading ||
                _currentCatalogViewport?.hasPendingDemand == true)) ||
        _currentCatalogViewport?.needsRefresh == true) {
      defer('home');
      if (retries == 0) _promotionTimer = null;
      return;
    }
    final target = _visiblePromotion(first, allowFirstLayout: opening);
    if (target == null) {
      defer('viewport');
      return;
    }
    final query = CatalogProductQuery(perPage: target.size, categoryIds: [id]);
    // The child rail sits above the grid. Loading its first page on tap makes
    // the entire grid jump after the product cards have already painted.
    final categories = ref.read(cmsPageLayoutProvider('category')).value;
    final settings = categories?.settings['category_general'];
    await target.cache.prepareList(
      query.toStoreApiQuery(),
      fromPromotion: true,
      withCategoryRail:
          categories?.enabled == true &&
          settings is Map &&
          settings['navigation_mode'] == 'products_with_children',
      // A fast category can beat Home's first product response. Re-check
      // the same visible design and enqueue only its two small thumbnails.
      onRows: (rows) =>
          _prepareThumbnails(first, rows, allowFirstLayout: opening),
    );
    if (!mounted) return;
    // Leave a quiet interval after the category response. Only an actual
    // subsequent on-screen page change can use the remaining slot.
    _promotionTimer = Timer(
      const Duration(seconds: 1),
      () => _allowBanner = true,
    );
  }

  bool _onPromotionTransition(ScrollEndNotification event) {
    if (!_allowBanner ||
        event.dragDetails != null ||
        event.metrics.axis != Axis.horizontal) {
      return false;
    }
    final metrics = event.metrics;
    if (metrics is! PageMetrics) return false;
    final slider = event.context
        ?.findAncestorWidgetOfExactType<HeroSliderBlockWidget>();
    final block = slider?.block;
    final page = metrics.page;
    if (block == null ||
        !block.autoPlay ||
        block.items.length < 2 ||
        page == null ||
        !page.isFinite ||
        (page - page.round()).abs() > .001 ||
        page < 0 ||
        page.round() >= block.items.length ||
        !_visibleBlocks.take(2).contains(block)) {
      return false;
    }
    // The visible Home slider has just settled. Give the next promotion
    // one interval to load. The next index matches the autoplay controller.
    final next = (page.round() + 1) % block.items.length;
    final action = block.items[next].action;
    if (action == null || action.type != 'search') return false;
    final term = action.value.trim();
    if (term.isEmpty ||
        term.length > 80 ||
        RegExp(r'[:@/\\?#&\x00-\x1f]').hasMatch(term)) {
      return false;
    }
    final target = _visiblePromotion(block);
    if (target == null) return false;
    _allowBanner = false;
    final query = CatalogProductQuery(perPage: target.size, search: term);
    unawaited(
      target.cache.prepareList(
        query.toStoreApiQuery(),
        fromPromotion: true,
        onRows: (rows) => _prepareThumbnails(block, rows),
      ),
    );
    return false;
  }

  ({PublicCatalogCache cache, int size})? _visiblePromotion(
    HomeBlock block, {
    bool allowFirstLayout = false,
  }) {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        !(ModalRoute.isCurrentOf(context) ?? false) ||
        !TickerMode.valuesOf(context).enabled ||
        !_scrollController.hasClients ||
        _scrollController.position.isScrollingNotifier.value ||
        _scrollController.offset != 0 ||
        (!allowFirstLayout &&
            _currentCatalogViewport?.hasPendingDemand != false) ||
        _currentCatalogViewport?.needsRefresh != false ||
        !ref.exists(catalogStoreApiClientProvider)) {
      return null;
    }
    final box = _blockKeys[block.id]?.currentContext?.findRenderObject();
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        box.size.isEmpty) {
      return null;
    }
    final Object? viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport is! RenderBox || !viewport.hasSize) return null;
    final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
    if (!top.isFinite ||
        top < 0 ||
        top + box.size.height > viewport.size.height) {
      return null;
    }
    final locale = Localizations.localeOf(context).toLanguageTag();
    final home = ref.read(homeLayoutProvider(locale));
    final design = ref.read(portableAppDesign58Provider);
    // A published shortcut can be fully tappable before its unrelated
    // product rows arrive. Check the exact in-progress design, never a
    // previous revision, and keep normal checks for images and banners.
    final initial = allowFirstLayout && home.isLoading && !home.hasValue;
    final layoutIdentity = initial
        ? ref
              .read(homeLayoutProgressProvider(locale))
              .value
              ?.catalogDesignIdentity
        : home.value?.catalogDesignIdentity;
    if ((home.isLoading && !initial) ||
        home.hasError ||
        design == null ||
        !identical(layoutIdentity, design) ||
        design.platform != CommercePlatform.wooCommerce ||
        design.storeOrigin.host != 'kidiastore.com' ||
        design.storeOrigin.scheme != 'https') {
      return null;
    }
    final layout = ref.read(cmsPageLayoutProvider('catalog')).value;
    if (layout == null || !layout.enabled) return null;
    final grid = layout.element('product_grid');
    final pageSize = grid.number('products_per_page', 20);
    if (!grid.enabled || !pageSize.isFinite) return null;
    final size = pageSize.round();
    if (size < 1 || size > 24) return null;
    final cache = ref.read(catalogStoreApiClientProvider);
    return cache is PublicCatalogCache ? (cache: cache, size: size) : null;
  }

  bool get _homeVisible {
    if (!mounted ||
        ModalRoute.isCurrentOf(context) != true ||
        !TickerMode.valuesOf(context).enabled ||
        Navigator.of(context, rootNavigator: true).canPop()) {
      return false;
    }
    final router = GoRouter.maybeOf(context);
    return router == null ||
        router.routerDelegate.currentConfiguration.uri.path == '/';
  }

  Future<void> _checkOpeningOffers() async {
    if (!mounted || !_claimLaunchCheck() || !_homeVisible) {
      return;
    }
    // Share the badge's cart read. This runs after Home paints and never
    // requests a second cart or retries a failed bootstrap.
    final result = await ref
        .read(cartControllerProvider.future)
        .then<CartViewState?>(
          (value) => value,
          onError: (Object _, StackTrace _) => null,
        );
    if (!mounted || result == null) return;
    void present(int elapsed) {
      if (!_homeVisible ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
          !_scrollController.hasClients ||
          _scrollController.position.pixels >
              _scrollController.position.minScrollExtent) {
        return;
      }
      // A cart refresh may replace the first snapshot during the popup delay.
      // Only use the newest completed read, without starting another request.
      final latest = ref.read(cartControllerProvider);
      final current = latest.asData?.value;
      if (latest.isLoading || current?.isRefreshing == true) {
        _openingCart ??= ref.listenManual(cartControllerProvider, (_, next) {
          if (next.isLoading || next.asData?.value.isRefreshing == true) return;
          _openingCart?.close();
          _openingCart = null;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) present(elapsed);
          });
          WidgetsBinding.instance.ensureVisualUpdate();
        });
        return;
      }
      if (current == null ||
          current.hasPendingMutation ||
          current.lastErrorMessage != null ||
          current.cart.errors.isNotEmpty ||
          current.cart.launchOffers?.isNotEmpty != true) {
        return;
      }
      final now = DateTime.now();
      final offers = current.cart.launchOffers!
          .where((offer) => offer.activeAt(now))
          .toList();
      if (offers.isEmpty) return;
      final delay = offers
          .map((o) => o.popupDelay)
          .reduce((a, b) => a < b ? a : b);
      if (delay > elapsed) {
        _openingTimer = Timer(
          Duration(seconds: delay - elapsed),
          () => present(delay),
        );
        return;
      }
      unawaited(showStoreOfferPopup(context, offers: offers));
    }

    // A first-install permission sheet can briefly cover the app.
    if (!mounted) return;
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.inactive) {
      _offerResume = AppLifecycleListener(
        onStateChange: (state) {
          if (state == AppLifecycleState.inactive) return;
          _offerResume?.dispose();
          _offerResume = null;
          if (state == AppLifecycleState.resumed) present(0);
        },
      );
    } else {
      present(0);
    }
  }

  bool _claimLaunchCheck() =>
      (AppConfig.hasConfiguredStore || ref.exists(cartControllerProvider)) &&
      ref.read(_checkedLaunchStores).add(AppConfig.apiBaseUrl);

  void _startBrowsing() {
    if (_currentCatalogViewport == null || !_scrollController.hasClients) {
      return;
    }
    final position = _scrollController.position;
    if (position.userScrollDirection != ScrollDirection.reverse ||
        position.pixels <= position.minScrollExtent) {
      return;
    }
    _scrollController.removeListener(_startBrowsing);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _browseAhead = true);
    });
  }

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController()..addListener(_startBrowsing);
    _previewScrollSubscription = CmsPreviewLayoutBridge.homeScrollDeltas.listen(
      _scrollPreviewBy,
    );
    // Selection is a command: repeated clicks on the same ID must still run.
    _previewFocusSubscription = CmsPreviewLayoutBridge.homeFocusTargets.listen(
      _focusPreviewTarget,
    );
  }

  @override
  void dispose() {
    _promotionTimer?.cancel();
    _openingTimer?.cancel();
    _openingCart?.close();
    _offerResume?.dispose();
    _shortcutResume?.dispose();
    _previewScrollSubscription?.cancel();
    _previewFocusSubscription?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollPreviewBy(double delta) {
    if (!mounted || !_scrollController.hasClients || delta == 0) return;
    final ScrollPosition position = _scrollController.position;
    final double next = (position.pixels + delta)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if (next != position.pixels) _scrollController.jumpTo(next);
  }

  void _handleCmsPreviewPointerSignal(PointerSignalEvent event) {
    // CanvasKit runs inside a scaled WordPress iframe, so drive the Home
    // controller explicitly instead of letting the parent page consume wheel.
    if (!AppConfig.isCmsPreview ||
        event is! PointerScrollEvent ||
        !_scrollController.hasClients) {
      return;
    }
    final ScrollPosition position = _scrollController.position;
    final double next = (position.pixels + event.scrollDelta.dy)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if (next != position.pixels) {
      _scrollController.jumpTo(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(homeScrollToTopProvider, (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        unawaited(
          _scrollController.animateTo(
            _scrollController.position.minScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          ),
        );
      });
    });
    final String locale = Localizations.localeOf(context).toLanguageTag();
    final bool arabic = Localizations.localeOf(context).languageCode == 'ar';
    final identity = ref.watch(applicationIdentity58Provider);
    final storeName = identity?['app_name'] as String? ?? AppConfig.storeName;
    final savedDesign = AppConfig.isCmsPreview
        ? null
        : ref.watch(portableAppDesign58Provider);
    final catalogDemand = savedDesign?.platform == CommercePlatform.wooCommerce
        ? ref.watch(homeCatalogViewportProvider(locale))
        : null;
    _currentCatalogViewport = catalogDemand;

    final homeProvider = homeLayoutProvider(locale);
    final AsyncValue<HomeLayout> homeLayoutAsync = ref.watch(homeProvider);
    void readPendingCatalogRows() {
      if (!mounted ||
          !identical(catalogDemand, _currentCatalogViewport) ||
          catalogDemand?.hasPendingDemand != true) {
        return;
      }
      final current = ref.read(homeProvider);
      if (current.isLoading || current.hasError) return;
      // Start the shared read now. Invalidation alone would make these
      // already-visible cards wait for another frame before sending the query.
      final _ = ref.refresh(homeProvider);
    }

    if (catalogDemand != null) {
      catalogDemand.setVisible(
        (ModalRoute.isCurrentOf(context) ?? true) &&
            TickerMode.valuesOf(context).enabled,
      );
      void refreshOnReturn() {
        if (!mounted ||
            !identical(catalogDemand, _currentCatalogViewport) ||
            !catalogDemand.needsRefresh) {
          return;
        }
        final state = ref.read(homeProvider);
        if (!state.isLoading &&
            (!state.hasError || HomeReadSession.isTransient(state.error!))) {
          ref.invalidate(homeProvider);
        }
      }

      if (catalogDemand.needsRefresh) {
        WidgetsBinding.instance.addPostFrameCallback((_) => refreshOnReturn());
      }
      ref.listen(homeProvider, (_, next) {
        if (!next.isLoading && catalogDemand.needsRefresh) {
          scheduleMicrotask(refreshOnReturn);
          return;
        }
        if (!next.isLoading &&
            !next.hasError &&
            catalogDemand.hasPendingDemand) {
          scheduleMicrotask(readPendingCatalogRows);
        }
      });
    }
    // The read session already recovers verified Home content in this scope.
    // On retry after a real error, replace the error with loading immediately.
    final bool canReuseHome =
        homeLayoutAsync.hasValue &&
        !homeLayoutAsync.hasError &&
        (catalogDemand == null ||
            identical(
              homeLayoutAsync.value?.catalogDesignIdentity,
              savedDesign,
            ));
    final AsyncValue<CmsPageLayout> chromeState = ref.watch(
      cmsPageLayoutProvider('home'),
    );
    final CmsPageLayout? loadedChrome = chromeState.value;
    if (loadedChrome == null && !chromeState.hasError) {
      return const Scaffold(body: SafeArea(child: _HomeLoadingState()));
    }
    final CmsPageLayout chrome = loadedChrome ?? CmsPageLayout.fallback('home');
    Widget renderLayout(HomeLayout layout, {bool acceptCatalogDemand = true}) {
      // Start with the first visible, current design. Catalog pages can still
      // be loading after the customer can already interact with Home.
      if (!_openingChecked &&
          !kIsWeb &&
          !AppConfig.isCmsPreview &&
          AppConfig.commercePlatform == CommercePlatform.wooCommerce &&
          acceptCatalogDemand &&
          (catalogDemand == null ||
              identical(layout.catalogDesignIdentity, savedDesign))) {
        _openingChecked = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_checkOpeningOffers());
        });
      }
      _visibleBlocks = layout.enabledBlocks
          .where((HomeBlock block) => block is! AppHeaderBlock)
          .toList(growable: false);
      if (_promotionTimer == null &&
          !kIsWeb &&
          !AppConfig.isCmsPreview &&
          defaultTargetPlatform == TargetPlatform.android &&
          catalogDemand != null &&
          ((canReuseHome && !homeLayoutAsync.isLoading) ||
              (homeLayoutAsync.isLoading &&
                  !homeLayoutAsync.hasValue &&
                  identical(layout.catalogDesignIdentity, savedDesign))) &&
          savedDesign?.storeOrigin.host == 'kidiastore.com' &&
          Uri.tryParse(AppConfig.apiBaseUrl)?.host == 'kidiastore.com') {
        // The startup catalog already has the first request. Allow the
        // visible shortcut to prepare without waiting for its last image.
        _promotionTimer = Timer(
          const Duration(milliseconds: 120),
          _prepareShortcut,
        );
      }
      final renderer = HomeBlockRenderer(
        blocks: _visibleBlocks,
        scrollController: _scrollController,
        keyForBlock: _keyForBlock,
        onCatalogDemand: catalogDemand == null || !acceptCatalogDemand
            ? null
            : (blockId) {
                if (mounted &&
                    identical(catalogDemand, _currentCatalogViewport) &&
                    catalogDemand.request(blockId)) {
                  // Collect every visible row measured in this frame before
                  // starting a single hydration, including duplicate sources.
                  scheduleMicrotask(readPendingCatalogRows);
                }
              },
        onAction: (HomeAction action) {
          if (action.type == 'retry_home') {
            catalogDemand?.forceRefresh();
            ref.invalidate(homeLayoutProvider(locale));
          } else {
            _handleHomeAction(context: context, action: action);
          }
        },
      );
      return NotificationListener<ScrollEndNotification>(
        onNotification: _onPromotionTransition,
        child: renderer,
      );
    }

    return CmsPageScaffold(
      layout: chrome,
      defaultTitle: storeName,
      scrollController: _scrollController,
      actions: <CmsPageHeaderAction>[
        CmsPageHeaderAction(
          type: 'search',
          icon: Icons.search_rounded,
          tooltip: arabic ? 'بحث' : 'Search',
          onPressed: () => showCatalogSearch(context),
        ),
        CmsPageHeaderAction(
          type: 'cart',
          icon: Icons.shopping_bag_outlined,
          tooltip: arabic ? 'السلة' : 'Cart',
          onPressed: () => context.push('/cart'),
        ),
        CmsPageHeaderAction(
          type: 'wishlist',
          icon: Icons.favorite_border_rounded,
          tooltip: arabic ? 'المفضلة' : 'Wishlist',
          onPressed: () => context.go('/wishlist'),
        ),
        CmsPageHeaderAction(
          type: 'account',
          icon: Icons.person_outline_rounded,
          tooltip: arabic ? 'حسابي' : 'Account',
          onPressed: () => context.go('/account'),
        ),
      ],
      body: SafeArea(
        bottom: false,
        child: Listener(
          onPointerSignal: _handleCmsPreviewPointerSignal,
          child: RefreshIndicator(
            onRefresh: () {
              catalogDemand?.forceRefresh();
              return ref.refresh(homeLayoutProvider(locale).future);
            },
            child: CustomScrollView(
              controller: _scrollController,
              // Keep offscreen banners and categories out of startup.
              scrollCacheExtent: _browseAhead && catalogDemand != null
                  ? const ScrollCacheExtent.viewport(1.25)
                  : null,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                homeLayoutAsync.when(
                  skipLoadingOnReload: catalogDemand == null && canReuseHome,
                  skipLoadingOnRefresh: catalogDemand == null && canReuseHome,
                  data: renderLayout,
                  loading: () {
                    return ValueListenableBuilder<HomeLayout?>(
                      valueListenable: ref.watch(
                        homeLayoutProgressProvider(locale),
                      ),
                      builder: (context, layout, _) {
                        if (layout != null) {
                          return renderLayout(
                            catalogDemand == null
                                ? layout
                                : layout.keepResolvedCatalogFrom(
                                    ref
                                        .read(homeReadSessionProvider)
                                        .lastReadableLayout(locale),
                                  ),
                          );
                        }
                        if (canReuseHome) {
                          return renderLayout(
                            homeLayoutAsync.requireValue,
                            acceptCatalogDemand: false,
                          );
                        }
                        return const SliverFillRemaining(
                          hasScrollBody: false,
                          child: _HomeLoadingState(),
                        );
                      },
                    );
                  },
                  error: (Object error, StackTrace stackTrace) {
                    return SliverMainAxisGroup(
                      slivers: <Widget>[
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: _HomeErrorState(
                            message: _resolveErrorMessage(error),
                            onRetry: () {
                              catalogDemand?.forceRefresh();
                              ref.invalidate(homeLayoutProvider(locale));
                            },
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Key _keyForBlock(String blockId) =>
      _blockKeys.putIfAbsent(blockId, GlobalKey.new);

  void _focusPreviewTarget(String target) {
    final int request = ++_focusRequest;
    schedulePreviewFocus(() {
      if (request != _focusRequest) return;
      if (!mounted || !_scrollController.hasClients) return;
      if (target.startsWith('__wheel__:')) {
        final double? delta = double.tryParse(target.split(':').last);
        if (delta == null || delta == 0) return;
        final ScrollPosition position = _scrollController.position;
        final double next = (position.pixels + delta)
            .clamp(position.minScrollExtent, position.maxScrollExtent)
            .toDouble();
        if (next != position.pixels) _scrollController.jumpTo(next);
        return;
      }
      if (target == 'header') {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
        );
        return;
      }
      if (target == 'footer') {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
        );
        return;
      }
      final BuildContext? blockContext = _blockKeys[target]?.currentContext;
      if (blockContext != null) {
        focusPreviewSection(blockContext);
        return;
      }
      final int index = _visibleBlocks.indexWhere(
        (HomeBlock block) => block.id == target,
      );
      if (index < 0 || _visibleBlocks.isEmpty) return;
      final double fraction = index / _visibleBlocks.length;
      _scrollController
          .animateTo(
            _scrollController.position.maxScrollExtent * fraction,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
          )
          .then((_) {
            if (!mounted || request != _focusRequest) return;
            final BuildContext? context = _blockKeys[target]?.currentContext;
            if (context != null && context.mounted) {
              focusPreviewSection(context);
            }
          });
    });
  }

  static String _resolveErrorMessage(Object error) {
    if (error is HomeRepositoryException) {
      return error.message;
    }

    return 'تعذر تحميل الصفحة الرئيسية حاليًا.';
  }

  static void _handleHomeAction({
    required BuildContext context,
    required HomeAction action,
  }) {
    final String value = action.value.trim();
    final String encodedValue = Uri.encodeComponent(value);

    switch (action.type) {
      case 'product':
        if (value.isEmpty) {
          _showMissingActionValue(context);
          return;
        }
        context.push('/product/$encodedValue');
        return;

      case 'category':
        if (value.isEmpty) {
          _showMissingActionValue(context);
          return;
        }
        context.push('/products?category=$encodedValue');
        return;

      case 'collection':
        if (value.isEmpty) {
          _showMissingActionValue(context);
          return;
        }
        context.push('/collection/$encodedValue');
        return;

      case 'brand':
        if (value.isEmpty) {
          _showMissingActionValue(context);
          return;
        }
        context.push('/brand/$encodedValue');
        return;

      case 'brands':
        context.push('/brands');
        return;

      case 'search':
        if (value.isEmpty) {
          unawaited(showCatalogSearch(context));
          return;
        }
        context.push('/search?q=$encodedValue');
        return;

      case 'cart':
        context.push('/cart');
        return;

      case 'bundle':
        if (value.isEmpty) {
          _showMissingActionValue(context);
          return;
        }
        context.push('/bundle/$encodedValue');
        return;

      case 'account':
        context.go('/account');
        return;

      case 'wishlist':
        context.go('/wishlist');
        return;

      case 'support':
        context.push('/support');
        return;

      case 'external':
        final route = AppPageLink.fromStoreUrl(value, AppConfig.apiBaseUrl);
        if (route != null) {
          context.push(route);
        } else {
          _showMessage(
            context,
            Localizations.localeOf(context).languageCode == 'ar'
                ? 'هذه الوجهة غير متاحة داخل التطبيق.'
                : 'This destination is unavailable in the app.',
          );
        }
        return;

      default:
        _showMessage(context, 'هذا الإجراء غير مدعوم حاليًا.');
        return;
    }
  }

  static void _showMissingActionValue(BuildContext context) {
    _showMessage(context, 'بيانات الوجهة غير مكتملة.');
  }

  static void _showMessage(BuildContext context, String message) {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _HomeLoadingState extends StatelessWidget {
  const _HomeLoadingState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: CircularProgressIndicator(),
      ),
    );
  }
}

class _HomeErrorState extends StatelessWidget {
  const _HomeErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 56,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'تحقق من الاتصال ثم حاول مرة أخرى.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}
