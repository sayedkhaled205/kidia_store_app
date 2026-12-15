import 'package:mobishop_store_app/features/page_builder/presentation/widgets/preview_edit_region.dart';
import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/mobishop_colors.dart';
import '../core/config/app_config.dart';
import '../core/app_design/app_design_bundle58.dart';
import '../core/app_design/app_design_providers58.dart';
import '../core/network/public_catalog_cache.dart';
import '../features/catalog/domain/queries/catalog_product_query.dart';
import '../features/catalog/presentation/providers/catalog_providers.dart';
import '../core/localization/app_locale_provider.dart';
import '../core/commerce/commerce_connection.dart';
import '../features/auth/presentation/providers/native_auth_providers.dart';
import '../features/account/application/account_deletion_recovery.dart';
import '../core/analytics/mobile_analytics.dart';
import '../features/page_builder/domain/cms_page_layout.dart';
import '../features/page_builder/domain/cms_footer_label.dart';
import '../features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import '../features/home/data/home_read_session.dart';
import '../features/home/presentation/providers/home_providers.dart';
import '../features/catalog/presentation/providers/catalog_category_providers.dart';

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const List<_NavigationItem> _items = [
    _NavigationItem(
      id: 'home',
      label: 'الرئيسية',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
    ),
    _NavigationItem(
      id: 'categories',
      label: 'الأقسام',
      icon: Icons.grid_view_outlined,
      selectedIcon: Icons.grid_view_rounded,
    ),
    _NavigationItem(
      id: 'wishlist',
      label: 'المفضلة',
      icon: Icons.favorite_border_rounded,
      selectedIcon: Icons.favorite_rounded,
    ),
    _NavigationItem(
      id: 'account',
      label: 'حسابي',
      icon: Icons.person_outline_rounded,
      selectedIcon: Icons.person_rounded,
    ),
    _NavigationItem(
      id: 'sale',
      label: 'التخفيضات',
      icon: Icons.percent_rounded,
      selectedIcon: Icons.percent_rounded,
    ),
    _NavigationItem(
      id: 'search',
      label: 'البحث',
      icon: Icons.search_rounded,
      selectedIcon: Icons.search_rounded,
    ),
    _NavigationItem(
      id: 'cart',
      label: 'السلة',
      icon: Icons.shopping_bag_outlined,
      selectedIcon: Icons.shopping_bag,
    ),
    _NavigationItem(
      id: 'orders',
      label: 'الطلبات',
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long,
    ),
  ];

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell>
    with WidgetsBindingObserver {
  bool _footerHidden = false;
  bool _wasBackgrounded = false;
  String _discountsFooterPage = 'home';
  static const List<_NavigationItem> _items = MainShell._items;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.read(mobileAnalyticsProvider).trackInBackground('app_open');
    // Start the public login configuration after the first frame, while the
    // customer browses. Opening sign-in then reuses the same in-flight/result.
    if ((AppConfig.isCmsPreview || AppConfig.hasConfiguredStore) &&
        AppConfig.commercePlatform == CommercePlatform.wooCommerce) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(
          ref
              .read(nativeAuthConfigProvider.future)
              .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
        );
      });
    }
    // Layout providers own completion-based 15-second polling. A second shell
    // timer would invalidate slow initial reads before the page can open.
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _listTimer?.cancel();
      if (ref.exists(catalogStoreApiClientProvider)) {
        final cache = ref.read(catalogStoreApiClientProvider);
        if (cache is PublicCatalogCache) cache.discardPreparedLists();
      }
      _listCache = null;
      _wasBackgrounded = true;
    }
    if (!AppConfig.isCmsPreview && state == AppLifecycleState.resumed) {
      ref.invalidate(accountDeletionRecoveryProvider);
      if (_wasBackgrounded) {
        _wasBackgrounded = false;
        ref.read(mobileAnalyticsProvider).trackInBackground('app_resume');
      }
      // Live revisions and the layout providers already refresh healthy data.
      // Do not tear down their reads every time the phone returns to this app.
      _retryFailedRemoteSettings();
    }
  }

  void _retryFailedRemoteSettings() {
    final locale = ref.read(appLocaleProvider).toLanguageTag();
    final home = homeLayoutProvider(locale);
    if (ref.exists(home)) {
      final state = ref.read(home);
      final stale = ref.exists(homeReadSessionProvider) &&
          ref.read(homeReadSessionProvider).isStale(locale);
      final transientError =
          state.hasError && HomeReadSession.isTransient(state.error!);
      if (!state.isLoading && (transientError || stale)) ref.invalidate(home);
    }
    for (final page in AppDesignBundle58.pages) {
      final chrome = cmsPageLayoutProvider(page);
      if (!ref.exists(chrome)) continue;
      final state = ref.read(chrome);
      if (!state.isLoading && state.hasError) ref.invalidate(chrome);
    }
  }

  @override
  void dispose() {
    _cancelPreparation();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(accountDeletionRecoveryProvider);
    final String routePath = GoRouterState.of(context).uri.path;
    final String page = _pageForPath(routePath);
    final AsyncValue<CmsPageLayout> pageLayoutState = ref.watch(
      cmsPageLayoutProvider(page),
    );
    final bool waitingForLayout =
        pageLayoutState.value == null && !pageLayoutState.hasError;
    final CmsPageLayout pageLayout =
        pageLayoutState.value ?? CmsPageLayout.fallback(page);
    // A native saved design has already validated all page switches. Do
    // not build three unrelated page layouts just to decide footer visibility.
    final saved =
        !kIsWeb &&
            !AppConfig.isCmsPreview &&
            AppConfig.appDesignBundle.isNotEmpty &&
            AppConfig.commercePlatform == CommercePlatform.wooCommerce &&
            defaultTargetPlatform == TargetPlatform.android
        ? ref.watch(portableAppDesign58Provider)
        : null;
    bool available(String key) =>
        saved?.pageEnabled(key) ??
        ref.watch(cmsPageLayoutProvider(key)).value?.enabled ??
        true;
    final Map<String, bool> pageAvailability = <String, bool>{
      'home': available('home'),
      'categories': available('category'),
      'wishlist': available('wishlist'),
      'account': available('account'),
    };
    final CmsPageComponent footer = pageLayout.footer;
    final double footerIconSize = footer
        .number('icon_size', 24)
        .clamp(14, 40)
        .toDouble();
    final double footerIconBoxSize = (footerIconSize + 4)
        .clamp(28, 48)
        .toDouble();
    final double footerLabelSize = footer
        .number('label_size', 11)
        .clamp(8, 20)
        .toDouble();
    final String? footerFontFamily = switch (pageLayout.string(
      'font_family',
      'system',
    )) {
      'poppins' => 'Poppins',
      'roboto' => 'Roboto',
      'noto_sans_arabic' => 'Noto Sans Arabic',
      'serif' => 'serif',
      'monospace' => 'monospace',
      _ => null,
    };
    var placements = _footerPlacements(footer);
    // A product action layout can remain saved when selecting navigation.
    // Render navigation defaults without rewriting its saved purchase layout.
    final footerJson = footer.json('layout_json');
    final configuredIds = <String>[];
    if (footerJson['items'] is List) {
      configuredIds.addAll((footerJson['items'] as List).map((id) => '$id'));
    }
    if (footerJson['rows'] is List) {
      for (final row in footerJson['rows'] as List) {
        if (row is! Map || row['columns'] is! List) continue;
        for (final column in row['columns'] as List) {
          if (column is Map && column['items'] is List) {
            configuredIds.addAll((column['items'] as List).map((id) => '$id'));
          }
        }
      }
    }
    if (page == 'product' &&
        footer.string('style', 'product_action') != 'product_action' &&
        placements.every((p) => p.id.isEmpty) &&
        configuredIds.any(
          (id) => ['share', 'like', 'add_to_cart'].contains(id),
        )) {
      placements = _items
          .take(4)
          .map((item) => _FooterPlacement(item.id, 25, 0))
          .toList();
    }
    final List<String> order = placements
        .map((placement) => placement.id)
        .toList(growable: false);
    final List<MapEntry<int, _NavigationItem>> visibleItems = order
        .where((String id) => pageAvailability[id] ?? true)
        .map((id) {
          final int index = _items.indexWhere((item) => item.id == id);
          return index < 0
              ? null
              : MapEntry<int, _NavigationItem>(index, _items[index]);
        })
        .whereType<MapEntry<int, _NavigationItem>>()
        .toList(growable: false);
    final rowCount = placements.map((p) => p.row).toSet().length;
    final minimumRowHeight =
        footerIconBoxSize +
        (footer.boolean('show_labels', true)
            ? MediaQuery.textScalerOf(context).scale(footerLabelSize) * 1.6 +
                  footer.number('icon_label_gap', 3).clamp(0, 12)
            : 0) +
        8;
    final compactIosFooter = !AppConfig.isCmsPreview &&
        Theme.of(context).platform == TargetPlatform.iOS &&
        (page == 'home' || page == 'category');
    final footerHeight = footer.number('height', 64).clamp(48, 100).toDouble() *
        (compactIosFooter ? .95 : 1);
    final requiredHeight =
        minimumRowHeight.clamp(48, double.infinity).toDouble() * rowCount;
    final Color activeColor = _cmsColor(
      footer.string('active_color', '#1F6F61'),
      MobiShopColors.primaryDark,
    );
    final Color inactiveColor = _cmsColor(
      footer.string('inactive_color', '#6B7280'),
      MobiShopColors.textSecondary,
    );
    final Color backgroundColor = _cmsColor(
      footer.string('background_color', '#FFFFFF'),
      MobiShopColors.surface,
    );
    return PopScope<Object?>(
      canPop: widget.navigationShell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleSystemBack();
      },
      child: Scaffold(
        body: NotificationListener<NavigationNotification>(
          onNotification: (NavigationNotification notification) {
            // A non-home branch at its own root still reports canHandlePop:false,
            // but the PopScope above intercepts that pop to return to Home, so
            // Android must not be told the framework can't handle back here.
            if (!notification.canHandlePop &&
                widget.navigationShell.currentIndex != 0) {
              NavigationNotification(canHandlePop: true).dispatch(context);
              return true;
            }
            return false;
          },
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (ScrollUpdateNotification notification) {
              if (!footer.boolean('hide_on_scroll', false) ||
                  notification.metrics.axis != Axis.vertical ||
                  notification.scrollDelta == null) {
                return false;
              }
              final bool hidden = notification.scrollDelta! > 0;
              if (hidden != _footerHidden) {
                setState(() => _footerHidden = hidden);
              }
              return false;
            },
            child: widget.navigationShell,
          ),
        ),
        bottomNavigationBar:
            waitingForLayout ||
                !footer.enabled ||
                routePath == '/search' ||
                (_footerHidden && footer.boolean('hide_on_scroll', false)) ||
                visibleItems.isEmpty ||
                (page == 'product' &&
                    footer.string('style', 'navigation') == 'product_action')
            ? null
            : PreviewEditRegion(page: page, target: 'footer', child: SafeArea(
                top: false,
                bottom:
                    !AppConfig.isCmsPreview ||
                    footer.boolean('safe_area', true),
                // The app already reserves the device's home-indicator inset.
                minimum: EdgeInsets.only(
                  bottom: View.of(context).viewPadding.bottom > 0 ? 0 : 6,
                ),
                child: Padding(
                  padding: EdgeInsets.only(
                    top:
                        footer.number('margin_top', 0).clamp(0, 80) +
                        footer.number('space_up', 0).clamp(0, 80),
                    bottom:
                        footer.number('margin_bottom', 0).clamp(0, 80) +
                        footer.number('space_down', 0).clamp(0, 80),
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: backgroundColor,
                      border: Border(
                        top: BorderSide(
                          color: _cmsColor(
                            footer.string('border_color', '#E2E6E4'),
                            MobiShopColors.divider,
                          ),
                          width: footer.number('border_width', 1),
                        ),
                      ),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(footer.number('top_radius', 0)),
                      ),
                      boxShadow: footer.string('shadow', 'subtle') == 'none'
                          ? null
                          : <BoxShadow>[
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha:
                                      footer.string('shadow', 'subtle') ==
                                          'strong'
                                      ? .18
                                      : .08,
                                ),
                                blurRadius:
                                    footer.string('shadow', 'subtle') ==
                                        'strong'
                                    ? 16
                                    : 6,
                              ),
                            ],
                    ),
                    child: Padding(
                      key: const Key('cms-bottom-navigation'),
                      padding: EdgeInsets.symmetric(
                        horizontal:
                            MediaQuery.sizeOf(context).width *
                                footer
                                    .number('side_spacing_percent', 5)
                                    .clamp(0, 25) /
                                100 +
                            footer.number('horizontal_padding', 0).clamp(0, 32),
                      ),
                      child: SizedBox(
                        key: const Key('cms-bottom-navigation-size'),
                        height: footerHeight < requiredHeight
                            ? requiredHeight
                            : footerHeight,
                        child: _footerGrid(placements, visibleItems, (entry) {
                          final item = entry.value;
                          final selected =
                              entry.key == widget.navigationShell.currentIndex;
                          final color = selected ? activeColor : inactiveColor;
                          final iconColor =
                              item.id == 'sale' &&
                                  footer.boolean(
                                    'sale_use_custom_icon_color',
                                    false,
                                  )
                              ? _cmsColor(
                                  footer.string('sale_icon_color', ''),
                                  color,
                                )
                              : color;
                          return InkWell(
                            key: Key('cms-bottom-nav-${item.id}'),
                            onTap: () => _openBranch(
                              ref,
                              entry.key,
                              visibleItems: visibleItems,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                _NavigationIcon(
                                  boxKey: Key(
                                    'cms-bottom-nav-icon-box-${item.id}',
                                  ),
                                  icon: _footerIcon(footer, item, selected),
                                  color: iconColor,
                                  size: footerIconSize,
                                  boxSize: footerIconBoxSize,
                                ),
                                if (footer.boolean(
                                  'show_labels',
                                  true,
                                )) ...<Widget>[
                                  SizedBox(
                                    key: Key(
                                      'cms-bottom-nav-icon-label-gap-${item.id}',
                                    ),
                                    height: footer
                                        .number('icon_label_gap', 3)
                                        .clamp(0, 12),
                                  ),
                                  SizedBox(
                                    key: Key(
                                      'cms-bottom-nav-label-box-${item.id}',
                                    ),
                                    height:
                                        MediaQuery.textScalerOf(
                                          context,
                                        ).scale(footerLabelSize) *
                                        1.6,
                                    child: Center(
                                      child: Text(
                                        _footerLabel(footer, item),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: color,
                                          fontSize: footerLabelSize,
                                          fontFamily: footerFontFamily,
                                          height: 1.3,
                                          fontWeight: selected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                ),
              )),
      ),
    );
  }

  Future<void> _handleSystemBack() async {
    final shell = widget.navigationShell;
    final index = shell.currentIndex;
    final navigator = shell.route.branches[index].navigatorKey.currentState;
    // Nested routes and their payment/form guards take priority over Home.
    if (navigator != null && await navigator.maybePop()) return;
    if (!mounted ||
        widget.navigationShell.currentIndex != index ||
        index == 0 ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    _openBranch(ref, 0);
  }

  Widget _footerGrid(
    List<_FooterPlacement> placements,
    List<MapEntry<int, _NavigationItem>> visibleItems,
    Widget Function(MapEntry<int, _NavigationItem>) tile,
  ) {
    final entries = {for (final entry in visibleItems) entry.value.id: entry};
    final rows = placements.map((p) => p.row).toSet();
    return Column(
      children: [
        for (final row in rows)
          Expanded(
            child: Row(
              key: Key('cms-footer-row-$row'),
              children: [
                for (final placement in placements.where((p) => p.row == row))
                  Expanded(
                    flex: (placement.width * 100).round().clamp(1, 10000),
                    child: entries[placement.id] == null
                        ? const SizedBox.shrink()
                        : tile(entries[placement.id]!),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  List<_FooterPlacement> _footerPlacements(CmsPageComponent footer) {
    final json = footer.json('layout_json');
    final rawRows = json['rows'];
    if (rawRows is List && rawRows.isNotEmpty) {
      final result = <_FooterPlacement>[];
      final seen = <String>{};
      for (final indexed in rawRows.take(3).indexed) {
        final rawRow = indexed.$2;
        if (rawRow is! Map || rawRow['columns'] is! List) continue;
        final columns = rawRow['columns'] as List;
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
                          _items.any((item) => item.id == id) && seen.add(id),
                    )
                    .toList()
              : <String>[];
          if (items.isEmpty) {
            result.add(_FooterPlacement('', width, indexed.$1));
          } else {
            for (final id in items) {
              result.add(
                _FooterPlacement(id, width / items.length, indexed.$1),
              );
            }
          }
        }
      }
      if (result.isNotEmpty) return result;
    }
    final legacyItems = json['items'];
    final ids = legacyItems is List
        ? legacyItems.map((item) => '$item').toSet().toList()
        : _items.take(4).map((item) => item.id).toList();
    return ids.map((id) => _FooterPlacement(id, 100 / ids.length, 0)).toList();
  }

  IconData _footerIcon(
    CmsPageComponent footer,
    _NavigationItem item,
    bool selected,
  ) {
    final String variant = footer.string('${item.id}_icon_variant', '');
    if (AppConfig.isCmsPreview &&
        _usesApplicationFooterIcon(item.id, variant)) {
      return selected ? item.selectedIcon : item.icon;
    }
    return switch (item.id) {
      'home' =>
        variant == 'filled' || selected
            ? Icons.home_rounded
            : variant == 'rounded'
            ? Icons.other_houses_outlined
            : Icons.home_outlined,
      'categories' =>
        variant == 'list'
            ? Icons.view_list_outlined
            : variant == 'category'
            ? Icons.category_outlined
            : selected
            ? Icons.grid_view_rounded
            : Icons.grid_view_outlined,
      'wishlist' =>
        variant == 'bookmark'
            ? (selected ? Icons.bookmark : Icons.bookmark_border)
            : selected
            ? Icons.favorite_rounded
            : Icons.favorite_border_rounded,
      'account' =>
        variant == 'profile'
            ? Icons.manage_accounts_outlined
            : variant == 'circle'
            ? Icons.account_circle_outlined
            : selected
            ? Icons.person_rounded
            : Icons.person_outline_rounded,
      'sale' => switch (variant) {
        'tag' => selected ? Icons.sell_rounded : Icons.sell_outlined,
        'ticket' =>
          selected
              ? Icons.confirmation_number_rounded
              : Icons.confirmation_number_outlined,
        'flame' =>
          selected
              ? Icons.local_fire_department_rounded
              : Icons.local_fire_department_outlined,
        _ => Icons.percent_rounded,
      },
      'search' =>
        variant == 'classic'
            ? Icons.search
            : variant == 'minimal'
            ? Icons.manage_search_outlined
            : Icons.search_rounded,
      'cart' =>
        variant == 'cart'
            ? Icons.shopping_cart_outlined
            : variant == 'basket'
            ? Icons.shopping_basket_outlined
            : Icons.shopping_bag_outlined,
      'orders' =>
        variant == 'box'
            ? Icons.inventory_2_outlined
            : variant == 'list'
            ? Icons.format_list_bulleted_rounded
            : Icons.receipt_long_outlined,
      _ => selected ? item.selectedIcon : item.icon,
    };
  }

  bool _usesApplicationFooterIcon(String item, String variant) {
    final String normalized = variant.trim();
    return normalized.isEmpty ||
        switch (item) {
          'home' => normalized == 'home',
          'categories' => normalized == 'grid',
          'wishlist' => normalized == 'heart' || normalized == 'rounded',
          'account' => normalized == 'person',
          _ => false,
        };
  }

  String _footerLabel(CmsPageComponent footer, _NavigationItem item) {
    final String configured = footer.string('${item.id}_label', '').trim();
    final String english = switch (item.id) {
      'home' => 'Home',
      'categories' => 'Categories',
      'wishlist' => 'Wishlist',
      'account' => 'Account',
      'sale' => 'Discounts',
      'search' => 'Search',
      'cart' => 'Cart',
      'orders' => 'Orders',
      _ => item.label,
    };
    final bool arabic = Localizations.localeOf(context).languageCode == 'ar';
    return cmsFooterLabel(configured, arabic ? item.label : english, <String>[
      english,
      item.label,
    ]);
  }

  String _pageForPath(String path) {
    if (path == '/home' || path == '/') return 'home';
    // The catalog screen owns the sale content. Retain the footer that
    // provides the Discounts tab when visiting it.
    if (path == '/discounts') return _discountsFooterPage;
    if (path == '/categories') return 'category';
    if (path.startsWith('/product/')) return 'product';
    if (path.startsWith('/wishlist')) return 'wishlist';
    if (path.startsWith('/account')) return 'account';
    if (path.startsWith('/categories/') ||
        path.startsWith('/collection/') ||
        path.startsWith('/brand/') ||
        path.startsWith('/tag/') ||
        path.startsWith('/products')) {
      return 'catalog';
    }
    return widget.navigationShell.currentIndex == 0
        ? 'home'
        : widget.navigationShell.currentIndex == 1
        ? 'category'
        : widget.navigationShell.currentIndex == 2
        ? 'wishlist'
        : widget.navigationShell.currentIndex == 3
        ? 'account'
        : 'catalog';
  }

  Timer? _listTimer;
  final _requested = <String>{};
  PublicCatalogCache? _listCache;

  void _cancelPreparation() {
    _listTimer?.cancel();
    _listCache?.discardPreparedLists();
    _listCache = null;
  }

  // Limit work to a visible neighbouring destination after the current
  // tab has settled. No work on launch, deep links or background transitions.
  void _prepareNeighbour(
    String from,
    List<MapEntry<int, _NavigationItem>> visible,
  ) {
    _listTimer?.cancel();
    final to = switch (from) {
      'account' => 'wishlist',
      'wishlist' => 'sale',
      _ => null,
    };
    if (to == null ||
        _requested.contains(to) ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        AppConfig.isCmsPreview ||
        AppConfig.commercePlatform != CommercePlatform.wooCommerce ||
        ref.read(nativeHomeOriginProvider) == null) {
      return;
    }
    final here = visible.indexWhere((e) => e.value.id == from);
    final there = visible.indexWhere((e) => e.value.id == to);
    if (here < 0 || there < 0 || (here - there).abs() != 1) return;

    final design = ref.read(portableAppDesign58Provider);
    _listTimer = Timer(
      Duration(milliseconds: from == 'account' ? 260 : 2200),
      () {
        if (!mounted ||
            WidgetsBinding.instance.lifecycleState !=
                AppLifecycleState.resumed ||
            !identical(design, ref.read(portableAppDesign58Provider)) ||
            GoRouterState.of(context).uri.path != '/$from') {
          return;
        }
        final cache = ref.read(catalogStoreApiClientProvider);
        if (cache is! PublicCatalogCache) return;

        CatalogProductQuery query;
        if (to == 'sale') {
          final state = ref.read(cmsPageLayoutProvider('catalog'));
          final layout = state.value;
          if (state.isLoading ||
              state.hasError ||
              layout == null ||
              !layout.enabled) {
            return;
          }
          final grid = layout.element('product_grid');
          final limit = grid.number('products_per_page', 20);
          if (!grid.enabled || !limit.isFinite || limit < 1 || limit > 24) {
            return;
          }
          query = CatalogProductQuery(onSale: true, perPage: limit.round());
        } else {
          query = CatalogProductQuery(
            perPage: 12,
            sort: CatalogSort.popularity,
          );
        }
        _listCache = cache;
        _requested.add(to);
        unawaited(cache.prepareList(query.toStoreApiQuery()));
      },
    );
  }

  void _openBranch(
    WidgetRef ref,
    int index, {
    List<MapEntry<int, _NavigationItem>> visibleItems = const [],
  }) {
    if (index == 0 && widget.navigationShell.currentIndex == 0) {
      ref.read(homeScrollToTopProvider.notifier).request();
    }
    final itemId = _items[index].id;
    _prepareNeighbour(itemId, visibleItems);
    if (itemId == 'sale') {
      _discountsFooterPage = _pageForPath(GoRouterState.of(context).uri.path);
    }
    final route = switch (itemId) {
      'search' => '/search',
      'cart' => '/cart',
      'orders' => '/orders',
      _ => null,
    };
    if (route != null) {
      context.push(route);
      return;
    }
    if (index == 0 && !AppConfig.isCmsPreview) {
      ref.invalidate(homeLayoutProvider);
    }
    if (index == 1) {
      ref.read(categoryEntryRevisionProvider.notifier).enter();
    }
    widget.navigationShell.goBranch(
      index,
      initialLocation:
          index == 1 || index == widget.navigationShell.currentIndex,
    );
  }
}

class _NavigationIcon extends StatelessWidget {
  const _NavigationIcon({
    required this.boxKey,
    required this.icon,
    required this.color,
    required this.size,
    required this.boxSize,
  });

  final Key boxKey;
  final IconData icon;
  final Color color;
  final double size;
  final double boxSize;

  @override
  Widget build(BuildContext context) {
    // Material glyphs occupy different fractions of the same nominal size.
    // Balance the default tab glyphs inside the existing shared icon box.
    final double scale = switch (icon) {
      Icons.home_outlined => 0.94,
      Icons.grid_view_rounded || Icons.grid_view_outlined => 0.97,
      Icons.percent_rounded ||
      Icons.person_rounded ||
      Icons.person_outline_rounded => 1.10,
      Icons.favorite_rounded || Icons.favorite_border_rounded => 0.91,
      _ => 1,
    };
    return SizedBox.square(
      key: boxKey,
      dimension: boxSize,
      child: Center(
        child: Icon(
          icon,
          color: color,
          size: (size * scale).clamp(0, boxSize).toDouble(),
        ),
      ),
    );
  }
}

Color _cmsColor(String value, Color fallback) {
  final String normalized = value.replaceFirst('#', '');
  if (!RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(normalized)) return fallback;
  return Color(int.parse('FF$normalized', radix: 16));
}

class _FooterPlacement {
  const _FooterPlacement(this.id, this.width, this.row);
  final int row;

  final String id;
  final double width;
}

class _NavigationItem {
  const _NavigationItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String id;

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
