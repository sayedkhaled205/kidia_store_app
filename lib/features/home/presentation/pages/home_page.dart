import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/core/app_design/application_identity_provider58.dart';
import 'package:mobishop_store_app/core/app_design/app_design_providers58.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/features/home/data/repositories/home_repository_impl.dart';
import 'package:mobishop_store_app/features/home/data/home_read_session.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_layout.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_renderer.dart';
import 'package:mobishop_store_app/features/search/presentation/catalog_search_launcher.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_preview_layout_bridge.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/preview_focus_frame.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/cms_page_chrome.dart';
import 'package:mobishop_store_app/core/push/app_page_link.dart';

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

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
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
      if (!current.isLoading && !current.hasError) ref.invalidate(homeProvider);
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
      _visibleBlocks = layout.enabledBlocks
          .where((HomeBlock block) => block is! AppHeaderBlock)
          .toList(growable: false);
      return HomeBlockRenderer(
        blocks: _visibleBlocks,
        scrollController: _scrollController,
        keyForBlock: _keyForBlock,
        onCatalogDemand: catalogDemand == null || !acceptCatalogDemand
            ? null
            : (blockId) {
                if (mounted &&
                    identical(catalogDemand, _currentCatalogViewport) &&
                    catalogDemand.request(blockId)) {
                  readPendingCatalogRows();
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
