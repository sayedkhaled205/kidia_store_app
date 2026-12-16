import 'dart:async';
import 'package:mobishop_store_app/core/app_design/application_identity_provider58.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/app/app.dart';
import 'package:mobishop_store_app/app/app_router.dart';
import 'package:mobishop_store_app/app/footer_navigation_icon.dart';
import 'package:mobishop_store_app/app/main_shell.dart';
import 'package:mobishop_store_app/app/app_startup_provider.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/core/localization/app_locale_provider.dart';
import 'package:mobishop_store_app/features/auth/presentation/auth_screen.dart';
import 'package:mobishop_store_app/features/auth/presentation/providers/native_auth_providers.dart';
import 'package:mobishop_store_app/features/brands/domain/entities/store_brand.dart';
import 'package:mobishop_store_app/features/brands/domain/repositories/brands_repository.dart';
import 'package:mobishop_store_app/features/brands/presentation/brands_screen.dart';
import 'package:mobishop_store_app/features/brands/presentation/providers/brands_providers.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_filter_data.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_variation.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_category_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/pages/catalog_product_list_screen.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_layout.dart';
import 'package:mobishop_store_app/features/home/presentation/pages/home_page.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';
import 'package:mobishop_store_app/features/cart/presentation/adapters/product_purchase_selection.dart'
    as cart_selection;
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/product/presentation/product_detail_screen.dart';
import 'package:mobishop_store_app/features/search/presentation/search_screen.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';

import 'features/product/support/product_test_data.dart';
import 'features/auth/support/idle_native_auth_actions.dart';

void main() {
  for (final back in ['header', 'system']) {
    testWidgets('Home category shortcut returns to Home with $back back', (tester) async {
      final router = createAppRouter();
      await _pumpStartedApp(tester, router: router,
        homeContent: HomeLayout(version: 1, page: 'home', locale: 'ar',
          updatedAt: DateTime(2026), blocks: [const QuickLinksBlock(
            id: 'shortcuts', enabled: true,
            title: null, subtitle: null, layout: 'row', columns: 4,
            imageShape: 'circle', itemSize: 64, gap: 12, showLabels: true,
            labelColor: '#111111', labelSize: 12,
            items: [QuickLinkItem(id: 'kids', label: 'Kids shortcut',
              imageUrl: '', subtitle: null,
              action: HomeAction(type: 'category', value: '17'))],
          )]),
        homeLayout: CmsPageLayout.fallback('home'),
        catalogLayout: CmsPageLayout.fallback('catalog'));
      await tester.tap(find.text('Kids shortcut'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.last.matchedLocation, '/products');
      expect(tester.widget<CatalogProductListScreen>(find.byType(CatalogProductListScreen)).request.categoryId, 17);
      if (back == 'header') {
        await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      } else {
        expect(await router.routerDelegate.popRoute(), isTrue);
      }
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/');
      expect(find.byType(HomePage), findsOneWidget);
      expect(find.text('Kids shortcut'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _disposeApp(tester, router);
    });
  }

  for (final locale in [const Locale('en'), const Locale('ar')]) {
    testWidgets('footer keeps five centered tabs and a two-tone flame in ${locale.languageCode}', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.reset);
      final router = createAppRouter();
      const ids = ['home', 'categories', 'sale', 'wishlist', 'account'];
      await _pumpStartedApp(
        tester,
        router: router,
        locale: locale,
        catalogRepository: _DiscountsCatalogRepository(),
        homeLayout: _navigationLayout(
          'home',
          height: 64,
          iconSize: 24,
          items: ids,
          saleIconVariant: 'flame',
          saleIconColor: '#256B73',
          saleUseCustomIconColor: true,
          iconSettings: const {
            'sale_use_custom_icon_fill_color': true,
            'sale_icon_fill_color': '#FFC21A',
            'wishlist_use_custom_icon_color': true,
            'wishlist_icon_color': '#993311',
            'account_use_custom_icon_fill_color': true,
            'account_icon_fill_color': '#33EECC',
          },
        ),
        catalogLayout: CmsPageLayout.fallback('catalog'),
      );

      for (final selected in [false, true]) {
        if (selected) {
          await tester.tap(find.byKey(const Key('cms-bottom-nav-sale')));
          await tester.pumpAndSettle();
          expect(router.routeInformationProvider.value.uri.path, '/discounts');
        }
        final footer = tester.getRect(find.byKey(const Key('cms-bottom-navigation-size')));
        final width = footer.width / 5;
        final centerY = tester.getCenter(find.byKey(const Key('cms-bottom-nav-icon-box-home'))).dy;
        for (final (index, id) in ids.indexed) {
          final box = find.byKey(Key('cms-bottom-nav-icon-box-$id'));
          final column = locale.languageCode == 'ar' ? 4 - index : index;
          final center = tester.getCenter(box);
          expect(center.dx, closeTo(footer.left + (column + .5) * width, .001));
          expect(center.dy, closeTo(centerY, .001));
          expect(tester.getSize(box), const Size.square(28));
          expect(tester.getSize(find.byKey(Key('cms-bottom-nav-$id'))).width, closeTo(width, .001));
          if (id == 'sale') {
            final paint = find.descendant(of: box, matching: find.byType(CustomPaint));
            final flame = tester.widget<CustomPaint>(paint).painter! as FooterFlamePainter;
            expect(tester.getCenter(paint), center);
            expect(flame.outline, const Color(0xFF256B73));
            expect(flame.fill, const Color(0xFFFFC21A));
            expect(flame.selected, selected);
          } else {
            final glyph = find.descendant(of: box, matching: find.byType(Icon));
            // Scaling about the center can introduce floating-point rounding.
            expect(tester.getCenter(glyph), offsetMoreOrLessEquals(center, epsilon: 1e-9));
            if (id == 'wishlist') expect(tester.widget<Icon>(glyph).color, const Color(0xFF993311));
            if (id == 'account') expect(tester.widget<Icon>(glyph).color, const Color(0xFF33EECC));
          }
        }
        expect(tester.takeException(), isNull);
      }
      await _disposeApp(tester, router);
    });

    testWidgets('configured Discounts opens only sale products in ${locale.languageCode}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      final router = createAppRouter();
      final catalog = _DiscountsCatalogRepository();
      final label = locale.languageCode == 'ar' ? 'التخفيضات' : 'Discounts';
      final useCustomColor = locale.languageCode == 'en';
      await _pumpStartedApp(
        tester,
        router: router,
        locale: locale,
        catalogRepository: catalog,
        homeContent: HomeLayout(
          version: 1,
          page: 'home',
          locale: locale.languageCode,
          updatedAt: DateTime(2026),
          blocks: const [],
        ),
        homeLayout: _navigationLayout(
          'home',
          height: 64,
          iconSize: 24,
          items: const ['home', 'categories', 'sale', 'wishlist', 'account'],
          saleIconVariant: 'ticket',
          saleIconColor: '#D97706',
          saleUseCustomIconColor: useCustomColor,
        ),
        catalogLayout: CmsPageLayout.fallback('catalog'),
      );

      final sale = find.byKey(const Key('cms-bottom-nav-sale'));
      final saleIcon = find.descendant(of: sale, matching: find.byType(Icon));
      final saleLabel = find.descendant(of: sale, matching: find.text(label));
      expect(saleLabel, findsOne);
      expect(tester.widget<Icon>(saleIcon).icon, Icons.confirmation_number_outlined);
      expect(
        tester.widget<Icon>(saleIcon).color,
        useCustomColor ? const Color(0xFFD97706) : const Color(0xFF6B7280),
      );
      expect(tester.widget<Text>(saleLabel).style?.color, const Color(0xFF6B7280));
      expect(catalog.queries.where((query) => query.onSale == true), isEmpty);

      await tester.tap(sale);
      await tester.pumpAndSettle();

      expect(router.routeInformationProvider.value.uri.path, '/discounts');
      final screen = tester.widget<CatalogProductListScreen>(
        find.byType(CatalogProductListScreen),
      );
      expect(screen.request.collection, 'on_sale');
      expect(screen.request.title, label);
      expect(catalog.queries.last.onSale, isTrue);
      expect(
        tester.widget<Icon>(saleIcon).icon,
        Icons.confirmation_number_rounded,
      );
      expect(
        tester.widget<Icon>(saleIcon).color,
        useCustomColor ? const Color(0xFFD97706) : const Color(0xFF1F6F61),
      );
      expect(tester.widget<Text>(saleLabel).style?.color, const Color(0xFF1F6F61));
      final homeIcon = find.descendant(
        of: find.byKey(const Key('cms-bottom-nav-home')),
        matching: find.byType(Icon),
      );
      expect(tester.widget<Icon>(homeIcon).color, const Color(0xFF6B7280));
      expect(tester.getSize(sale).width, greaterThanOrEqualTo(48));

      router.push('/product/42');
      await tester.pumpAndSettle();
      expect(find.byType(ProductDetailScreen), findsOne);
      expect(await router.routerDelegate.popRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/discounts');

      expect(await router.routerDelegate.popRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/');
      expect(tester.widget<Icon>(saleIcon).icon, Icons.confirmation_number_outlined);
      expect(tester.takeException(), isNull);
      await _disposeApp(tester, router);
    });
  }

  for (final category in ['0', '-2', 'invalid']) {
    testWidgets('products route ignores invalid category $category', (tester) async {
      final router = createAppRouter(initialLocation: '/products?category=$category');
      await _pumpStartedApp(tester, router: router,
        catalogLayout: CmsPageLayout.fallback('catalog'));
      expect(tester.widget<CatalogProductListScreen>(find.byType(CatalogProductListScreen)).request.categoryId, isNull);
      expect(tester.takeException(), isNull);
      await _disposeApp(tester, router);
    });
  }

  for (final origin in ['/', '/categories', '/wishlist']) {
    testWidgets('search from $origin opens a product and returns to the same query', (tester) async {
      final router = createAppRouter(initialLocation: origin);
      await _pumpStartedApp(tester, router: router);
      router.push('/search?q=LOTSO');
      await tester.pumpAndSettle();
      router.push('/product/42');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(ProductDetailScreen), findsOneWidget);
      expect(await router.routerDelegate.popRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(ProductDetailScreen), findsNothing);
      expect(tester.widget<SearchScreen>(find.byType(SearchScreen)).initialQuery, 'LOTSO');
      expect(await router.routerDelegate.popRoute(), isTrue);
      // The restored Home has a continuously animated carousel.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(SearchScreen), findsNothing);
      await _disposeApp(tester, router);
    });
  }

  for (final path in ['/categories', '/wishlist', '/account']) {
    testWidgets('system back returns $path to Home before exiting', (tester) async {
      final router = createAppRouter(initialLocation: path);
      await _pumpStartedApp(tester, router: router);
      expect(await router.routerDelegate.popRoute(), isTrue);
      await tester.pump(const Duration(milliseconds: 350));
      expect(router.routeInformationProvider.value.uri.path, '/');
      expect(await router.routerDelegate.popRoute(), isFalse);
      await _disposeApp(tester, router);
    });
  }

  testWidgets('system back preserves product, modal and cart navigation', (tester) async {
    final router = createAppRouter(initialLocation: '/categories/17');
    await _pumpStartedApp(tester, router: router);
    router.push('/product/42');
    await tester.pumpAndSettle();
    final productContext = tester.element(find.byType(ProductDetailScreen));
    showDialog<void>(context: productContext, builder: (_) => const AlertDialog(title: Text('Back test dialog')));
    await tester.pumpAndSettle();
    expect(await router.routerDelegate.popRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Back test dialog'), findsNothing);
    expect(find.byType(ProductDetailScreen), findsOneWidget);
    router.push('/cart');
    await tester.pump(const Duration(milliseconds: 350));
    expect(await router.routerDelegate.popRoute(), isTrue);
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(ProductDetailScreen), findsOneWidget);
    expect(await router.routerDelegate.popRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/categories/17');
    expect(await router.routerDelegate.popRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/categories');
    await _disposeApp(tester, router);
  });

  testWidgets('system back root event forwards to Home detail without bypassing guards', (tester) async {
    final router = GoRouter(initialLocation: '/product/42', routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => MainShell(navigationShell: shell),
        branches: [StatefulShellBranch(routes: [GoRoute(
          path: '/', builder: (_, _) => const Scaffold(body: Text('Home')),
          routes: [GoRoute(path: 'product/:id', builder: (_, _) => const Scaffold(body: Text('Product')))],
        )])],
      ),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [cmsPageLayoutProvider.overrideWith((ref, page) async => CmsPageLayout.fallback(page))],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
    final detailContext = tester.element(find.text('Product'));
    final branch = Navigator.of(detailContext);
    final root = router.routerDelegate.navigatorKey.currentState!;
    branch.push(MaterialPageRoute<void>(builder: (_) => const PopScope(
      canPop: false, child: Scaffold(body: Text('Protected payment')),
    )));
    await tester.pumpAndSettle();
    expect(await root.maybePop(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Protected payment'), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/product/42');
    branch.pop();
    await tester.pumpAndSettle();
    expect(await root.maybePop(), isTrue);
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/');
    await _disposeApp(tester, router);
  });

  testWidgets('horizontal swipes keep navigation visible while vertical scrolling hides it', (tester) async {
    final router = createAppRouter(initialLocation: '/categories/17');
    await _pumpStartedApp(tester, router: router,
      catalogLayout: _navigationLayout('catalog', height: 64, iconSize: 24, hideOnScroll: true));
    final context = tester.element(find.byType(CatalogProductListScreen));
    void notify(AxisDirection direction, double delta) {
      ScrollUpdateNotification(metrics: FixedScrollMetrics(minScrollExtent: 0,
        maxScrollExtent: 200, pixels: 50, viewportDimension: 100,
        axisDirection: direction, devicePixelRatio: 1), context: context,
        scrollDelta: delta).dispatch(context);
    }
    notify(AxisDirection.right, 20);
    await tester.pump();
    expect(find.byKey(const Key('cms-bottom-navigation')), findsOneWidget);
    notify(AxisDirection.down, 20);
    await tester.pump();
    expect(find.byKey(const Key('cms-bottom-navigation')), findsNothing);
    notify(AxisDirection.down, -20);
    await tester.pump();
    expect(find.byKey(const Key('cms-bottom-navigation')), findsOneWidget);
    await _disposeApp(tester, router);
  });

  testWidgets('disabled account route respects the shared availability gate', (
    tester,
  ) async {
    final router = createAppRouter(initialLocation: '/account');
    await _pumpStartedApp(
      tester,
      router: router,
      accountLayout: _navigationLayout(
        'account',
        height: 64,
        iconSize: 24,
        enabled: false,
      ),
    );
    expect(
      find.text('تم إيقاف هذه الصفحة من إعدادات التطبيق.'),
      findsOneWidget,
    );
    await _disposeApp(tester, router);
  });
  testWidgets('app shows its startup splash safely', (tester) async {
    final Completer<void> startupCompleter = Completer<void>();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStartupProvider.overrideWith((ref) => startupCompleter.future),
        ],
        child: const MobiShopApp(),
      ),
    );

    expect(find.text(AppConfig.storeName), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Run with --dart-define=STORE_URL=https://shop.example and mock data.
  if (AppConfig.hasConfiguredStore && !AppConfig.isCmsPreview) {
    testWidgets('shared product opens on cold and warm launches and returns Home', (
      tester,
    ) async {
      final store = AppConfig.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
      tester.platformDispatcher.defaultRouteNameTestValue =
          '$store/app/product/656217';
      addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
      final router = createAppRouter();
      await _pumpStartedApp(
        tester,
        router: router,
        homeLayout: CmsPageLayout.fallback('home'),
        productLayout: CmsPageLayout.fallback('product'),
        homeContent: HomeLayout(
          version: 1,
          page: 'home',
          locale: 'ar',
          updatedAt: DateTime(2026),
          blocks: const [],
        ),
      );

      void expectProduct(int id) {
        expect(router.routerDelegate.currentConfiguration.uri.toString(), '/product/$id');
        final screen = tester.widget<ProductDetailScreen>(find.byType(ProductDetailScreen));
        expect(screen.productId, id);
      }

      expectProduct(656217);
      // A chart, photo viewer or other pageless product overlay must go
      // away when another shared product replaces the underlying page.
      const oldChart = Key('open-chart-of-first-product');
      final navigator = Navigator.of(
        tester.element(find.byType(ProductDetailScreen)),
      );
      navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(key: oldChart),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(oldChart), findsOneWidget);
      await router.routeInformationProvider.didPushRouteInformation(
        RouteInformation(uri: Uri.parse('$store/app/product/42?utm_source=wa')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(oldChart), findsNothing);
      expectProduct(42);
      expect(await router.routerDelegate.popRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(HomePage), findsOneWidget);

      await router.routeInformationProvider.didPushRouteInformation(
        RouteInformation(uri: Uri.parse('https://another.invalid/product/42')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomePage), findsOneWidget);
      expect(find.byType(ProductDetailScreen), findsNothing);
      expect(tester.takeException(), isNull);
      await _disposeApp(tester, router);
    });
  }

  testWidgets('product CMS action opens the real product details screen', (
    tester,
  ) async {
    final GoRouter router = createAppRouter(initialLocation: '/product/42');

    await _pumpStartedApp(tester, router: router);

    expect(find.byType(ProductDetailScreen), findsOneWidget);
    expect(find.byKey(const Key('cms-bottom-navigation')), findsNothing);
    expect(find.byKey(const Key('add-to-cart-button')), findsOneWidget);

    await _disposeApp(tester, router);
  });

  testWidgets('real product route opens options and adds selected variation', (
    tester,
  ) async {
    cart_selection.ProductPurchaseSelection? captured;
    final GoRouter router = createAppRouter(initialLocation: '/product/42');

    await _pumpStartedApp(
      tester,
      router: router,
      catalogRepository: ProductFakeCatalogRepository(
        product: variableProduct,
        variations: testVariations,
      ),
      addSelection: (selection) async {
        captured = selection;
        return const cart_selection.CartActionResult.success();
      },
    );

    final FilledButton initial = tester.widget<FilledButton>(
      find.byKey(const Key('add-to-cart-button')),
    );
    expect(initial.onPressed, isNotNull);
    expect(
      initial.style?.backgroundColor?.resolve(<WidgetState>{}),
      const Color(0xFF1D1D1D).withValues(alpha: 0.48),
    );
    expect(find.text('اختر خيارات المنتج أولًا.'), findsNothing);
    await tester.tap(find.byKey(const Key('add-to-cart-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product-options-sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('product-option-pa_color-blue')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('product-option-pa_size-m')));
    await tester.pumpAndSettle();
    final FilledButton selected = tester.widget<FilledButton>(
      find.byKey(const Key('add-to-cart-button')),
    );
    expect(
      selected.style?.backgroundColor?.resolve(<WidgetState>{}),
      const Color(0xFF1D1D1D),
    );
    await tester.tap(find.byKey(const Key('product-options-sheet-add')));
    await tester.pumpAndSettle();

    expect(captured?.productId, 103);
    expect(find.byKey(const Key('product-options-sheet')), findsNothing);
    await _disposeApp(tester, router);
  });

  testWidgets('category route keeps and selects bottom navigation', (
    tester,
  ) async {
    final GoRouter router = createAppRouter(initialLocation: '/categories/17');

    await _pumpStartedApp(tester, router: router);

    final CatalogProductListScreen screen = tester.widget(
      find.byType(CatalogProductListScreen),
    );
    expect(screen.request.categoryId, 17);

    final Icon categoryIcon = tester.widget<Icon>(
      find.descendant(
        of: find.byKey(const Key('cms-bottom-nav-categories')),
        matching: find.byType(Icon),
      ),
    );
    expect(categoryIcon.color, const Color(0xFF1F6F61));

    await _disposeApp(tester, router);
  });

  testWidgets('collection and brand CMS routes are registered', (tester) async {
    final GoRouter router = createAppRouter(
      initialLocation: '/collection/summer',
    );

    await _pumpStartedApp(tester, router: router);

    CatalogProductListScreen screen = tester.widget(
      find.byType(CatalogProductListScreen),
    );
    expect(screen.request.collection, 'summer');

    router.go('/brand/9');
    await tester.pumpAndSettle();

    screen = tester.widget(find.byType(CatalogProductListScreen));
    expect(screen.request.brandId, 9);

    router.go('/brands');
    await tester.pumpAndSettle();

    expect(find.byType(BrandsScreen), findsOneWidget);

    await _disposeApp(tester, router);
  });

  testWidgets('WooCommerce tag route loads only the named tag', (tester) async {
    final catalog = _DiscountsCatalogRepository();
    final router = createAppRouter(
      initialLocation: Uri(
        path: '/tag/124',
        queryParameters: {'name': 'New & Special'},
      ).toString(),
    );
    await _pumpStartedApp(tester, router: router, catalogRepository: catalog);

    final screen = tester.widget<CatalogProductListScreen>(
      find.byType(CatalogProductListScreen),
    );
    expect(screen.request.tagId, 124);
    expect(find.text('New & Special'), findsOneWidget);
    expect(catalog.queries.last.tagIds, [124]);

    await _disposeApp(tester, router);
  });

  testWidgets('search action passes its query to the search field', (
    tester,
  ) async {
    final GoRouter router = createAppRouter(
      initialLocation: '/search?q=dresses',
    );

    await _pumpStartedApp(tester, router: router);

    final TextField textField = tester.widget<TextField>(
      find.byType(TextField),
    );
    expect(textField.controller?.text, 'dresses');

    expect(find.byType(NavigationBar), findsNothing);

    await _disposeApp(tester, router);
  });

  testWidgets('bottom navigation exposes wishlist instead of search and cart', (
    tester,
  ) async {
    final GoRouter router = createAppRouter();

    await _pumpStartedApp(tester, router: router);

    expect(find.text('الرئيسية'), findsOneWidget);
    expect(find.text('الأقسام'), findsOneWidget);
    expect(find.text('المفضلة'), findsOneWidget);
    expect(find.text('حسابي'), findsOneWidget);
    expect(find.text('البحث'), findsNothing);
    expect(find.text('السلة'), findsNothing);

    await _disposeApp(tester, router);
  });

  testWidgets('disabled pages disappear from app navigation', (tester) async {
    final GoRouter router = createAppRouter();
    final CmsPageLayout wishlistLayout = _navigationLayout(
      'wishlist',
      height: 64,
      iconSize: 24,
      enabled: false,
    );

    await _pumpStartedApp(
      tester,
      router: router,
      wishlistLayout: wishlistLayout,
    );

    expect(find.byKey(const Key('cms-bottom-nav-wishlist')), findsNothing);
    expect(find.text('المفضلة'), findsNothing);
    expect(find.byKey(const Key('cms-bottom-nav-home')), findsOneWidget);

    await _disposeApp(tester, router);
  });

  testWidgets('wishlist keeps its enabled navigation footer visible', (
    tester,
  ) async {
    final GoRouter router = createAppRouter(initialLocation: '/wishlist');
    final CmsPageLayout wishlistLayout = _navigationLayout(
      'wishlist',
      height: 64,
      iconSize: 24,
    );

    await _pumpStartedApp(
      tester,
      router: router,
      wishlistLayout: wishlistLayout,
    );

    expect(find.byKey(const Key('cms-bottom-navigation')), findsOneWidget);
    expect(find.byKey(const Key('cms-bottom-nav-wishlist')), findsOneWidget);

    await _disposeApp(tester, router);
  });

  testWidgets(
    'footer balances five default glyphs without moving their tab centers',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.reset);
      final router = createAppRouter();
      const tabs = {
        'home': (Icons.home_rounded, 24.0),
        'categories': (Icons.grid_view_outlined, 23.28),
        'sale': (Icons.percent_rounded, 26.4),
        'wishlist': (Icons.favorite_border_rounded, 21.84),
        'account': (Icons.person_outline_rounded, 26.4),
      };

      await _pumpStartedApp(
        tester,
        router: router,
        locale: const Locale('en'),
        homeLayout: _navigationLayout(
          'home',
          height: 64,
          iconSize: 24,
          items: tabs.keys.toList(),
        ),
      );

      final footer = tester.getRect(
        find.byKey(const Key('cms-bottom-navigation-size')),
      );
      final tabWidth = footer.width / tabs.length;
      final firstBox = find.byKey(const Key('cms-bottom-nav-icon-box-home'));
      final iconCenterY = tester.getCenter(firstBox).dy;
      for (final (index, entry) in tabs.entries.indexed) {
        final box = find.byKey(Key('cms-bottom-nav-icon-box-${entry.key}'));
        final tab = find.byKey(Key('cms-bottom-nav-${entry.key}'));
        final glyph = find.descendant(of: box, matching: find.byType(Icon));
        final icon = tester.widget<Icon>(glyph);

        expect(icon.icon, entry.value.$1);
        expect(icon.size, closeTo(entry.value.$2, 0.001));
        expect(tester.getSize(box), const Size.square(28));
        expect(tester.getSize(tab).width, closeTo(tabWidth, 0.001));
        final center = tester.getCenter(box);
        expect(
          center.dx,
          closeTo(footer.left + (index + 0.5) * tabWidth, 0.001),
        );
        expect(center.dy, closeTo(iconCenterY, 0.001));
        expect(tester.getCenter(glyph), center);
      }

      await _disposeApp(tester, router);
    },
  );

  testWidgets(
    'each page uses its own footer sizing while keeping Arabic page labels',
    (tester) async {
      final GoRouter router = createAppRouter();
      final CmsPageLayout homeLayout = _navigationLayout(
        'home',
        height: 92,
        iconSize: 36,
        iconLabelGap: 9,
        items: const <String>['home', 'wishlist'],
      );
      final CmsPageLayout categoryLayout = _navigationLayout(
        'category',
        height: 64,
        iconSize: 24,
      );

      await _pumpStartedApp(
        tester,
        router: router,
        homeLayout: homeLayout,
        categoryLayout: categoryLayout,
      );

      final SizedBox footerSize = tester.widget<SizedBox>(
        find.byKey(const Key('cms-bottom-navigation-size')),
      );
      final Icon homeIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const Key('cms-bottom-nav-home')),
          matching: find.byType(Icon),
        ),
      );

      expect(footerSize.height, 92);
      expect(homeIcon.size, 36);
      final SizedBox homeIconBox = tester.widget<SizedBox>(
        find.byKey(const Key('cms-bottom-nav-icon-box-home')),
      );
      final SizedBox wishlistIconBox = tester.widget<SizedBox>(
        find.byKey(const Key('cms-bottom-nav-icon-box-wishlist')),
      );
      expect(homeIconBox.width, 40);
      expect(homeIconBox.height, 40);
      expect(wishlistIconBox.width, homeIconBox.width);
      expect(wishlistIconBox.height, homeIconBox.height);
      expect(
        tester
            .widget<SizedBox>(
              find.byKey(const Key('cms-bottom-nav-icon-label-gap-home')),
            )
            .height,
        9,
      );
      expect(
        tester
            .getCenter(find.byKey(const Key('cms-bottom-nav-icon-box-home')))
            .dy,
        tester
            .getCenter(
              find.byKey(const Key('cms-bottom-nav-icon-box-wishlist')),
            )
            .dy,
      );
      expect(find.text('الرئيسية'), findsOneWidget);
      expect(find.text('المفضلة'), findsOneWidget);
      expect(find.text('الأقسام'), findsNothing);
      expect(find.text('حسابي'), findsNothing);
      expect(find.text('Home'), findsNothing);
      expect(find.text('Categories'), findsNothing);

      await _disposeApp(tester, router);
    },
  );
  for (final style in ['navigation','minimal']) {
    testWidgets('product $style renders one navigation footer instead of purchase bar', (tester) async {
      final router=createAppRouter(initialLocation:'/product/42');
      await _pumpStartedApp(tester,router:router,productLayout:_navigationLayout('product',height:64,iconSize:24,style:style,items:['home','wishlist']));
      expect(find.byKey(const Key('cms-bottom-navigation')),findsOneWidget);
      expect(find.byKey(const Key('cms-bottom-nav-home')),findsOneWidget);
      expect(find.byKey(const Key('product-footer-size')),findsNothing);
      expect(find.byKey(const Key('add-to-cart-button')),findsNothing);
      expect(tester.takeException(),isNull);
      await _disposeApp(tester,router);
    });
  }
  testWidgets('switching product action layout to navigation uses defaults without modifying layout', (tester) async {
    final router=createAppRouter(initialLocation:'/product/42');
    final layout=_navigationLayout('product',height:64,iconSize:24,style:'navigation',items:['share','like','add_to_cart']);
    await _pumpStartedApp(tester,router:router,productLayout:layout);
    for(final id in ['home','categories','wishlist','account']) {
      expect(find.byKey(Key('cms-bottom-nav-$id')),findsOneWidget);
    }
    expect(layout.footer.json('layout_json')['rows'].toString(),contains('add_to_cart'));
    expect(find.byKey(const Key('product-footer-size')),findsNothing);
    await _disposeApp(tester,router);
  });

  testWidgets('footer preserves rows, empty columns and shared column widths in RTL', (tester) async {
    final router=createAppRouter();
    await _pumpStartedApp(tester,router:router,homeLayout:_navigationLayout('home',height:64,iconSize:24,rows:[
      {'columns': [ {'width':75,'items':['home','cart']}, {'width':25,'items':['wishlist']} ]},
      {'columns': [ {'width':25,'items':[]}, {'width':75,'items':['search']} ]},
    ]));
    Rect box(String id)=>tester.getRect(find.byKey(Key('cms-bottom-nav-$id')));
    final home=box('home'),cart=box('cart'),wish=box('wishlist'),search=box('search');
    expect(home.top,cart.top); expect(home.top,wish.top);
    expect(home.left,greaterThan(cart.left));
    expect(search.top,greaterThanOrEqualTo(home.bottom));
    expect(home.width/wish.width,closeTo(1.5,.01));
    expect(search.width/home.width,closeTo(2,.01));
    expect(tester.takeException(),isNull);
    await _disposeApp(tester,router);
  });

  testWidgets('compact footer keeps a 48 pixel target in every unlabelled row', (tester) async {
    final router = createAppRouter();
    await _pumpStartedApp(tester, router: router, homeLayout: _navigationLayout(
      'home', height: 64, iconSize: 32, showLabels: false, rows: [
        {'columns': [{'width': 100, 'items': ['home']}]},
        {'columns': [{'width': 100, 'items': ['wishlist']}]},
      ],
    ));
    for (final id in ['home', 'wishlist']) {
      expect(tester.getSize(find.byKey(Key('cms-bottom-nav-$id'))).height,
          greaterThanOrEqualTo(48));
    }
    expect(tester.takeException(), isNull);
    await _disposeApp(tester, router);
  });

  for (final item in ['search', 'cart', 'orders']) {
    testWidgets(
      'configured footer $item is visible and opens its existing route',
      (tester) async {
        final router = createAppRouter();
        await _pumpStartedApp(
          tester,
          router: router,
          homeLayout: _navigationLayout(
            'home',
            height: 64,
            iconSize: 24,
            items: ['home', item],
          ),
        );
        final target = find.byKey(Key('cms-bottom-nav-$item'));
        expect(target, findsOneWidget);
        await tester.tap(target);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        final uri =
            router.routerDelegate.currentConfiguration.last.matchedLocation;
        expect(uri, '/$item');
        if (item == 'orders') {
          expect(find.byType(AuthScreen), findsOneWidget);
          expect(find.byKey(const Key('auth-email')), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await _disposeApp(tester, router);
      },
    );
  }
}

Future<void> _pumpStartedApp(
  WidgetTester tester, {
  required GoRouter router,
  CmsPageLayout? homeLayout,
  CmsPageLayout? categoryLayout,
  CmsPageLayout? catalogLayout,
  CmsPageLayout? wishlistLayout,
  CmsPageLayout? productLayout,
  CmsPageLayout? accountLayout,
  HomeLayout? homeContent,
  Locale locale = const Locale('ar'),
  CatalogRepository catalogRepository = const _RouterCatalogRepository(),
  cart_selection.AddProductPurchaseSelection? addSelection,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appStartupProvider.overrideWith((ref) async {}),
        if (homeContent != null)
          homeLayoutProvider.overrideWith((ref, locale) async => homeContent),
        nativeAuthActionsProvider.overrideWithValue(IdleNativeAuthActions()),
        appLocaleProvider.overrideWithValue(locale),
        applicationIdentity58Provider.overrideWithValue({
          'language': locale.languageCode,
          'direction': locale.languageCode == 'ar' ? 'rtl' : 'ltr',
        }),
        catalogRepositoryProvider.overrideWithValue(catalogRepository),
        if (addSelection != null)
          addProductPurchaseSelectionProvider.overrideWithValue(addSelection),
        brandsRepositoryProvider.overrideWithValue(
          const _RouterBrandsRepository(),
        ),
        if (productLayout != null) cmsPageLayoutProvider('product').overrideWith((ref) async => productLayout),
        if (accountLayout != null) cmsPageLayoutProvider('account').overrideWith((ref) async => accountLayout),
        if (homeLayout != null)
          cmsPageLayoutProvider('home').overrideWith((ref) async => homeLayout),
        if (categoryLayout != null)
          cmsPageLayoutProvider(
            'category',
          ).overrideWith((ref) async => categoryLayout),
        if (catalogLayout != null)
          cmsPageLayoutProvider('catalog').overrideWith((ref) async => catalogLayout),
        if (wishlistLayout != null)
          cmsPageLayoutProvider(
            'wishlist',
          ).overrideWith((ref) async => wishlistLayout),
      ],
      child: MobiShopApp(router: router),
    ),
  );
  for (int index = 0; index < 8; index++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

CmsPageLayout _navigationLayout(
  String page, {
  required double height,
  required double iconSize,
  bool enabled = true,
  bool hideOnScroll = false,
  bool showLabels = true,
  double iconLabelGap = 3,
  List<Map<String,dynamic>>? rows,
  String? style,
  String? saleIconVariant,
  String? saleIconColor,
  bool? saleUseCustomIconColor,
  Map<String, dynamic> iconSettings = const {},
  List<String> items = const <String>[
    'home',
    'categories',
    'wishlist',
    'account',
  ],
}) {
  final CmsPageLayout fallback = CmsPageLayout.fallback(page);
  return CmsPageLayout(
    page: page,
    enabled: enabled,
    header: fallback.header,
    elements: fallback.elements,
    footer: CmsPageComponent(
      id: fallback.footer.id,
      type: fallback.footer.type,
      enabled: true,
      settings: <String, dynamic>{
        ...fallback.footer.settings,
        'layout_json': <String, dynamic>{
          'rows': rows ?? <Map<String, dynamic>>[
            <String, dynamic>{
              'columns': items
                  .map(
                    (String item) => <String, dynamic>{
                      'width': 100 / items.length,
                      'align': 'center',
                      'items': <String>[item],
                    },
                  )
                  .toList(growable: false),
            },
          ],
        },
        'style': style ?? fallback.footer.string('style','navigation'),
        'height': height,
        'hide_on_scroll': hideOnScroll,
        'show_labels': showLabels,
        'icon_size': iconSize,
        'icon_label_gap': iconLabelGap,
        'home_label': 'Home',
        'categories_label': 'Categories',
        'wishlist_label': 'Wishlist',
        'account_label': 'Account',
        'sale_icon_variant': ?saleIconVariant,
        'sale_icon_color': ?saleIconColor,
        'sale_use_custom_icon_color': ?saleUseCustomIconColor,
        ...iconSettings,
      },
    ),
  );
}

Future<void> _disposeApp(WidgetTester tester, GoRouter router) async {
  await tester.pumpWidget(const SizedBox.shrink());
  router.dispose();
}

class _RouterBrandsRepository implements BrandsRepository {
  const _RouterBrandsRepository();

  @override
  Future<StoreBrandPage> getBrands({
    required int page,
    required int perPage,
    required String search,
  }) async {
    return StoreBrandPage(
      items: const <StoreBrand>[
        StoreBrand(id: 9, name: 'Test Brand', slug: 'test-brand'),
      ],
      page: page,
      perPage: perPage,
      totalItems: 1,
      totalPages: 1,
    );
  }
}

class _DiscountsCatalogRepository extends _RouterCatalogRepository {
  final queries = <CatalogProductQuery>[];

  @override
  Future<CatalogPage<CatalogProduct>> getProducts(CatalogProductQuery query) {
    queries.add(query);
    return super.getProducts(query);
  }
}

class _RouterCatalogRepository implements CatalogRepository {
  const _RouterCatalogRepository();

  @override
  Future<CatalogPage<CatalogCategory>> getCategories(
    CatalogCategoryQuery query,
  ) async {
    return CatalogPage<CatalogCategory>(
      items: const <CatalogCategory>[],
      page: query.page,
      perPage: query.perPage,
      totalItems: 0,
      totalPages: 0,
    );
  }

  @override
  Future<CatalogFilterData> getFilterData(
    CatalogProductQuery query, {
    Iterable<String> attributeTaxonomies = const <String>[],
  }) async {
    return const CatalogFilterData();
  }

  @override
  Future<CatalogProduct> getProduct(int productId) async {
    return _product(productId);
  }

  @override
  Future<CatalogPage<CatalogProduct>> getProducts(
    CatalogProductQuery query,
  ) async {
    return CatalogPage<CatalogProduct>(
      items: <CatalogProduct>[_product(42)],
      page: query.page,
      perPage: query.perPage,
      totalItems: 1,
      totalPages: 1,
    );
  }

  @override
  Future<List<CatalogVariation>> getVariations(int productId) async {
    return const <CatalogVariation>[];
  }

  static CatalogProduct _product(int id) {
    return CatalogProduct(
      id: id,
      name: 'Test Product $id',
      slug: 'test-product-$id',
      type: 'simple',
      isInStock: true,
      isPurchasable: true,
      prices: const CatalogMoney(
        currencyCode: 'USD',
        currencySymbol: r'$',
        currencyMinorUnit: 2,
        priceMinor: '1999',
      ),
    );
  }
}
