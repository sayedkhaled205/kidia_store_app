import 'package:mobishop_store_app/features/home/presentation/pages/home_page.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_layout.dart';
import 'package:mobishop_store_app/features/home/data/models/home_block_model.dart';
import '../../../support/viewport_rotation.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_filter_sheet.dart';
import 'package:flutter/services.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/app/main_shell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/core/app_design/app_design_providers58.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_attribute.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_filter_data.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_variation.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_category_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';
import 'package:mobishop_store_app/features/catalog/presentation/pages/catalog_product_list_screen.dart';
import 'package:mobishop_store_app/features/categories/presentation/categories_screen.dart';
import 'package:mobishop_store_app/features/search/presentation/search_screen.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/cms_page_chrome.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_grid.dart';
import 'package:mobishop_store_app/features/brands/presentation/providers/brands_providers.dart';

void main() {
  testWidgets('size apply hides old cards through retry and reset', (tester) async {
    final repository = _DelayedSizeRepository();
    await tester.pumpWidget(
      _app(
        repository,
        const CatalogProductListScreen(
          request: CatalogProductListRequest(title: 'Shirts'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final grid = find.byType(CatalogProductGrid);
    expect(grid, findsOneWidget);
    final card = find.byKey(const ValueKey<int>(10));
    final oldCard = tester.getCenter(card);
    await tester.tap(find.byKey(const Key('catalog-size-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('catalog-size-pa_size-s')));
    await tester.pump();
    expect(repository.productQueries, hasLength(1));
    await tester.tap(find.byKey(const Key('catalog-size-apply')));
    await tester.pumpAndSettle();
    expect(repository.productQueries.last.attributes.single.terms, ['s']);
    expect(grid, findsNothing);
    expect(card, findsNothing);
    expect(find.byType(SliverGrid), findsOneWidget);
    expect(find.text('No products match your selection'), findsNothing);
    await tester.tapAt(oldCard);
    await tester.pump();
    expect(tester.takeException(), isNull);

    repository.filtered.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(grid, findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(repository.productQueries.last.attributes.single.terms, ['s']);
    expect(find.text('No products match your selection'), findsOneWidget);
    expect(grid, findsNothing);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(repository.productQueries.last.attributes, isEmpty);
    expect(grid, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 1.25]) {
    testWidgets('category artwork respects its display scale of $scale', (
      tester,
    ) async {
      final url = Uri.parse('https://example.test/category.jpg');
      await tester.pumpWidget(
        _app(
          _ScreenCatalogRepository(
            categoryLayout: 'visual_grid',
            imageScale: scale,
            rootImage: CatalogImage(source: url),
          ),
          const CategoriesScreen(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final photo = find.descendant(
        of: find.byKey(const Key('category-visual-image-1')),
        matching: find.byType(AppNetworkImage),
      ).first;
      final image = tester.widget<AppNetworkImage>(photo);
      expect(image.imageUrl, url.toString());
      expect(image.decodeAtDisplaySize, scale <= 1);
    });
  }

  testWidgets('Catalog page instantiates the same grid renderer used by Home', (tester) async {
    await tester.pumpWidget(_app(_ScreenCatalogRepository(),
      const CatalogProductListScreen(request: CatalogProductListRequest(title: 'Products'))));
    await tester.pumpAndSettle();
    expect(find.byType(CatalogProductGrid), findsOneWidget);
    expect(tester.widget<CatalogProductGrid>(find.byType(CatalogProductGrid)).sliver, isTrue);
  });
  viewportRotationTests('Home', (tester,size) => tester.pumpWidget(_app(_ScreenCatalogRepository(), const HomePage())));

  viewportRotationTests('Categories', (tester, size) => tester.pumpWidget(_app(_ScreenCatalogRepository(categoryLayout:'visual_grid'), const CategoriesScreen())));
  viewportRotationTests('Catalog', (tester, size) => tester.pumpWidget(_app(_ScreenCatalogRepository(), const CatalogProductListScreen(request:CatalogProductListRequest(title:'Products')))));
  viewportRotationTests('Search', (tester, size) => tester.pumpWidget(_app(_ScreenCatalogRepository(), const SearchScreen())));

  for (final profile in [
    (name: 'device insets', padding: null, viewPadding: null, viewInsets: null),
    (
      name: 'notched phone',
      padding: const FakeViewPadding(top: 186, bottom: 102),
      viewPadding: const FakeViewPadding(top: 186, bottom: 102),
      viewInsets: const FakeViewPadding(),
    ),
    (
      name: 'notched phone with keyboard',
      padding: const FakeViewPadding(top: 186),
      viewPadding: const FakeViewPadding(top: 186, bottom: 102),
      viewInsets: const FakeViewPadding(bottom: 300),
    ),
  ]) {
  testWidgets('fitting category cards stay fixed and expanded content scrolls (${profile.name})', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    if (profile.padding != null) {
      tester.view.padding = profile.padding!;
      tester.view.viewPadding = profile.viewPadding!;
      tester.view.viewInsets = profile.viewInsets!;
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetViewInsets);
    }
    await tester.pumpWidget(_app(
      _ScreenCatalogRepository(
        categoryLayout: 'visual_grid',
        gridColumns: 2,
        cardHeight: 170,
        additionalRoots: 3,
        navigationMode: 'expand_inline',
        rootViewAllMode: 'visible',
        nameHighlightEnabled: true,
      ),
      const CategoriesScreen(),
      shell: true,
    ));
    await tester.pumpAndSettle();
    final grid = find.byKey(const Key('category-layout-visual_grid'));
    final scrollable = find.descendant(of: grid, matching: find.byType(Scrollable)).first;
    ScrollPosition position() => tester.state<ScrollableState>(scrollable).position;
    final lastCard = find.byKey(const Key('category-visual-card-102'));
    final topCard = find.byKey(const Key('category-visual-card-1'));
    // A native safe area can leave the final lazy row outside the first
    // viewport. Reveal the full measured content before reading that card.
    final measurementHeight = tester.view.physicalSize.height +
        position().maxScrollExtent + 8;
    tester.view.physicalSize = Size(390, measurementHeight);
    await tester.pumpAndSettle();
    expect(lastCard, findsOneWidget);
    // Match a phone where the final card fits but the former spacer did not.
    // Use actual card bounds, not the full scroll extent, so extra trailing
    // content would still fail the no-scroll assertion below.
    final actualCardsExtent = tester.getBottomLeft(lastCard).dy - tester.getTopLeft(grid).dy;
    final chromeExtent = measurementHeight - position().viewportDimension;
    tester.view.physicalSize = Size(390, chromeExtent + actualCardsExtent + 8);
    await tester.pumpAndSettle();
    expect(position().maxScrollExtent, 0);
    expect(tester.getBottomLeft(lastCard).dy, lessThan(tester.getBottomLeft(grid).dy));
    expect(position().physics.shouldAcceptUserOffset(position()), isFalse);
    final fixed = tester.getTopLeft(topCard);
    final gesture = await tester.startGesture(tester.getCenter(topCard));
    await gesture.moveBy(const Offset(0, -50));
    await tester.pump();
    expect(tester.getTopLeft(topCard), fixed);
    await gesture.moveBy(const Offset(0, 110));
    await tester.pump();
    expect(tester.getTopLeft(topCard), fixed);
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.tap(topCard);
    await tester.pumpAndSettle();
    expect(position().maxScrollExtent, greaterThan(0));
    expect(position().physics.shouldAcceptUserOffset(position()), isTrue);
    await tester.drag(grid, const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(position().pixels, greaterThan(0));
    // iOS consumes part of a drag as touch slop. Keep exercising real gestures
    // until the child is reachable, rather than assuming a 180px drag reveals it.
    for (var attempt = 0;
        attempt < 3 && find.text('Dresses').hitTestable().evaluate().isEmpty;
        attempt++) {
      await tester.drag(grid, const Offset(0, -80));
      await tester.pumpAndSettle();
    }
    expect(find.text('Dresses').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Dresses').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Products in 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS}));
  }

  testWidgets('category loading uses the saved square grid', (tester) async {
    final ready = Completer<void>();
    await tester.pumpWidget(_app(
      _ScreenCatalogRepository(categoriesReady: ready.future, categoryLayout: 'visual_grid', gridColumns: 2, nameHighlightEnabled: true),
      const CategoriesScreen(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 2);
    expect(delegate.childAspectRatio, 1);
    expect(delegate.mainAxisExtent, isNull);
    ready.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('category-layout-visual_grid')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('toolbar keeps all configured slots while products load', (tester) async {
    final ready = Completer<void>();
    await tester.pumpWidget(_app(
      _ScreenCatalogRepository(productsReady: ready.future),
      const CatalogProductListScreen(request: CatalogProductListRequest(title: 'Search', search: 'shirt')),
      catalogToolbarStyle: 'flat',
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    for (final name in ['sort','size','color','filter']) {
      expect(find.byKey(Key('catalog-$name-button')), findsOneWidget);
    }
    final before = tester.getTopLeft(find.byKey(const Key('catalog-filter-button')));
    ready.complete();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(const Key('catalog-filter-button'))), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'configured toolbar slots stay visible; side panel does not duplicate filters',
    (tester) async {
      for (final style in ['flat', 'outlined']) {
        for (final empty in [true, false]) {
          await tester.pumpWidget(
            _app(
              _ScreenCatalogRepository(emptyProducts: empty),
              const CatalogProductListScreen(
                request: CatalogProductListRequest(title: 'Collection'),
              ),
              catalogToolbarStyle: style,
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('catalog-size-button')), findsOneWidget);
          expect(find.byKey(const Key('catalog-color-button')), findsOneWidget);
          await tester.tap(find.byKey(const Key('catalog-filter-button')));
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: find.byType(CatalogProductFilterSheet),
              matching: find.text('Size'),
            ),
            findsNothing,
          );
          expect(
            find.descendant(
              of: find.byType(CatalogProductFilterSheet),
              matching: find.text('Color'),
            ),
            findsNothing,
          );
          expect(find.text('Apply'), findsOneWidget);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      }
      expect(tester.takeException(), isNull);
    },
  );

  for (final direction in TextDirection.values) {
    testWidgets('Kids children share the products page $direction', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _ScreenCatalogRepository(
        categoryLayout: 'visual_grid',
        gridColumns: 2,
        deepTree: true,
        inlineSiblings: true,
        navigationMode: 'products_with_children',
        nameHighlightEnabled: true,
      );
      await tester.pumpWidget(
        _app(
          repository,
          const CategoriesScreen(),
          direction: direction,
          scale: 1.5,
          realCatalog: true,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Women').last);
      await tester.pumpAndSettle();
      expect(find.text('Dresses'), findsOneWidget);
      expect(find.byKey(const Key('category-products-rail')), findsNothing);
      await tester.tap(find.text('Dresses'));
      await tester.pumpAndSettle();
      final rail = find.byKey(const Key('category-products-rail'));
      expect(rail, findsOneWidget);
      expect(find.text('Shirt'), findsOneWidget);
      expect(
        tester.getBottomLeft(rail).dy,
        lessThanOrEqualTo(
          tester.getTopLeft(find.byKey(const Key('catalog-sort-button'))).dy,
        ),
      );
      final screen = find.byType(CatalogProductListScreen);
      final originalRoute = GoRouter.of(
        tester.element(screen),
      ).routerDelegate.currentConfiguration.uri;
      await tester.tap(find.text('Summer dresses'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CatalogProductListScreen>(
              find.byType(CatalogProductListScreen),
            )
            .request
            .categoryId,
        2,
      );
      expect(rail, findsOneWidget);
      expect(repository.productQueries.last.categoryIds, [4]);
      expect(
        GoRouter.of(
          tester.element(screen),
        ).routerDelegate.currentConfiguration.uri,
        originalRoute,
      );
      final card = find.byKey(const Key('category-products-card-4'));
      final surface = tester
          .widgetList<Container>(
            find.descendant(of: card, matching: find.byType(Container)),
          )
          .firstWhere((widget) => widget.foregroundDecoration != null);
      expect(
        (surface.foregroundDecoration as BoxDecoration).color!.a,
        closeTo(0.08, 0.001),
      );
      expect(find.byType(CategoryProductsCards), findsOneWidget);
      expect(
        tester
            .widget<CategoryProductsCards>(find.byType(CategoryProductsCards))
            .categories
            .length,
        4,
      );
      await tester.tap(find.text('Winter dresses'));
      await tester.pumpAndSettle();
      expect(repository.productQueries.last.categoryIds, [6]);
      expect(
        tester
            .widget<CategoryProductsCards>(find.byType(CategoryProductsCards))
            .selectedCategoryId,
        6,
      );
      expect(
        GoRouter.of(
          tester.element(screen),
        ).routerDelegate.currentConfiguration.uri,
        originalRoute,
      );
      await tester.tap(find.text('Winter dresses'));
      await tester.pumpAndSettle();
      expect(repository.productQueries.last.categoryIds, [2]);
      expect(rail, findsOneWidget);
      expect(
        GoRouter.of(
          tester.element(screen),
        ).routerDelegate.currentConfiguration.uri,
        originalRoute,
      );
      // One Back returns to the original category page, without child routes.
      GoRouter.of(tester.element(screen)).pop();
      await tester.pumpAndSettle();
      expect(find.text('Dresses'), findsOneWidget);
      expect(rail, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  for (final direction in TextDirection.values) {
    for (final count in [1, 2, 3, 4, 5, 7]) {
      testWidgets(
        'compact category row handles $count cards and large text $direction',
        (tester) async {
          tester.view.physicalSize = const Size(320, 600);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          int? chosen;
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: MediaQuery(
                  data: const MediaQueryData(
                    textScaler: TextScaler.linear(1.8),
                  ),
                  child: Directionality(
                    textDirection: direction,
                    child: CategoryProductsCards(
                      categories: List.generate(
                        count,
                        (i) => CatalogCategory(
                          id: i + 1,
                          name: 'Long category name $i',
                          slug: '$i',
                          nameHighlightEnabled: true,
                        ),
                      ),
                      onSelected: (category) => chosen = category.id,
                    ),
                  ),
                ),
              ),
            ),
          );
          final first = find.byKey(const Key('category-products-card-1'));
          final expected =
              (296 - 10 * (count <= 3 ? 2 : 3)) / (count == 4 ? 4 : count <= 3 ? 3 : 3.4);
          expect(tester.getSize(first).width, closeTo(expected, 0.1));
          final rail = find.byKey(const Key('category-products-rail'));
          final railBounds = tester.getRect(rail);
          if (count <= 4) {
            final last = find.byKey(Key('category-products-card-$count'));
            final firstBounds = tester.getRect(first);
            final lastBounds = tester.getRect(last);
            final groupLeft = firstBounds.left < lastBounds.left
                ? firstBounds.left
                : lastBounds.left;
            final groupRight = firstBounds.right > lastBounds.right
                ? firstBounds.right
                : lastBounds.right;
            expect(
              (groupLeft + groupRight) / 2,
              closeTo(railBounds.center.dx, 0.1),
            );
          } else {
            final fourth = tester.getRect(
              find.byKey(const Key('category-products-card-4')),
            );
            final visibleWidth = fourth.intersect(railBounds).width;
            expect(visibleWidth, greaterThan(10));
            expect(visibleWidth, lessThan(expected - 10));
          }
          await tester.tap(first);
          expect(chosen, 1);
          if (count >= 4) {
            await tester.drag(
              find.byKey(const Key('category-products-rail')),
              Offset(direction == TextDirection.rtl ? 500 : -500, 0),
            );
            await tester.pumpAndSettle();
            expect(
              find.byKey(Key('category-products-card-$count')),
              findsOneWidget,
            );
            final lastBounds = tester.getRect(
              find.byKey(Key('category-products-card-$count')),
            );
            expect(lastBounds.left, greaterThanOrEqualTo(railBounds.left));
            expect(lastBounds.right, lessThanOrEqualTo(railBounds.right));
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  for (final direction in TextDirection.values) {
    testWidgets(
      'Kids view all opens the correct catalog at each level $direction',
      (tester) async {
        tester.view.physicalSize = const Size(320, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          _app(
            _ScreenCatalogRepository(
              categoryLayout: 'visual_grid',
              gridColumns: 2,
              navigationMode: 'separate_page',
              nameHighlightEnabled: true,
              rootViewAllMode: 'visible',
              viewAllStyle: 'soft',
            ),
            const CategoriesScreen(),
            direction: direction,
            scale: 1.5,
          ),
        );
        await tester.pumpAndSettle();
        final button = find.byKey(const Key('category-view-all'));
        expect(button, findsOneWidget);
        expect(find.byKey(const Key('category-back-to-roots')), findsNothing);
        final rootStyle = tester.widget<OutlinedButton>(button).style!;
        final bounds = tester.getRect(button);
        expect(bounds.left, greaterThanOrEqualTo(0));
        expect(bounds.right, lessThanOrEqualTo(320));
        expect(bounds.height, greaterThanOrEqualTo(32));
        expect(rootStyle.backgroundColor!.resolve({})!.a, 1);
        expect(rootStyle.textStyle!.resolve({})!.fontSize, 13);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('All products'), findsOneWidget);
        final context = tester.element(find.text('All products'));
        GoRouter.of(context).pop();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Women').last);
        await tester.pumpAndSettle();
        final childStyle = tester.widget<OutlinedButton>(button).style!;
        expect(
          childStyle.backgroundColor!.resolve({}),
          rootStyle.backgroundColor!.resolve({}),
        );
        expect(tester.getSize(button), bounds.size);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('Products in 1'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'Android keeps edge back in non-home tabs after category depth clears',
    (tester) async {
      final flags = <bool>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
            flags.add(call.arguments as bool);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        _app(
          _ScreenCatalogRepository(
            categoryLayout: 'visual_grid',
            gridColumns: 2,
            navigationMode: 'separate_page',
            deepTree: true,
          ),
          const CategoriesScreen(),
          shell: true,
        ),
      );
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.byType(CategoriesScreen)));
      expect(flags.last, isTrue);
      await tester.tap(find.text('Women').last);
      await tester.pumpAndSettle();
      await router.routerDelegate.popRoute();
      await tester.pumpAndSettle();
      expect(find.text('Men'), findsOneWidget);
      expect(
        flags.last,
        isTrue,
        reason:
            'Android must still send back to Flutter at the Categories root',
      );
      for (final tab in ['wishlist', 'account']) {
        router.go('/$tab');
        await tester.pumpAndSettle();
        expect(flags.last, isTrue);
      }
      await router.routerDelegate.popRoute();
      await tester.pumpAndSettle();
      expect(find.text('Home screen'), findsOneWidget);
      expect(flags.last, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );

  testWidgets('system back unwinds category levels before returning Home', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        _ScreenCatalogRepository(
          categoryLayout: 'visual_grid',
          gridColumns: 2,
          navigationMode: 'separate_page',
          deepTree: true,
        ),
        const CategoriesScreen(),
        shell: true,
      ),
    );
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.byType(CategoriesScreen)));
    await tester.tap(find.text('Women').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dresses').last);
    await tester.pumpAndSettle();
    expect(find.text('Summer dresses'), findsOneWidget);
    expect(await router.routerDelegate.popRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Dresses'), findsOneWidget);
    expect(find.text('Summer dresses'), findsNothing);
    expect(await router.routerDelegate.popRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Women'), findsOneWidget);
    expect(find.text('Men'), findsOneWidget);
    expect(await router.routerDelegate.popRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Home screen'), findsOneWidget);
    expect(await router.routerDelegate.popRoute(), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'system back from root navigator respects category depth and dialogs',
    (tester) async {
      await tester.pumpWidget(
        _app(
          _ScreenCatalogRepository(
            categoryLayout: 'visual_grid',
            gridColumns: 2,
            navigationMode: 'separate_page',
            deepTree: true,
          ),
          const CategoriesScreen(),
          shell: true,
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(CategoriesScreen));
      final router = GoRouter.of(context);
      final root = router.routerDelegate.navigatorKey.currentState!;
      await tester.tap(find.text('Women').last);
      await tester.pumpAndSettle();
      showDialog<void>(
        context: context,
        builder: (_) => const AlertDialog(title: Text('Category dialog')),
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Category dialog'), findsNothing);
      expect(find.byKey(const Key('category-level-title')), findsOneWidget);
      expect(await root.maybePop(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Women'), findsOneWidget);
      expect(find.text('Men'), findsOneWidget);
      expect(find.text('Home screen'), findsNothing);
      // A retained category branch must not consume back from Wishlist.
      await tester.tap(find.text('Women'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cms-bottom-nav-wishlist')));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Home screen'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'visual cards apply saved height and image spacing at every level',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _app(
          _ScreenCatalogRepository(
            categoryLayout: 'visual_grid',
            gridColumns: 2,
            navigationMode: 'separate_page',
            deepTree: true,
            cardHeight: 192,
            imageScale: .95,
            nameHighlightEnabled: true,
          ),
          const CategoriesScreen(),
        ),
      );
      await tester.pumpAndSettle();
      for (final id in [1, 2]) {
        final card = find.byKey(Key('category-visual-card-$id'));
        // The material surface sits inside the card's one-pixel outline.
        expect(tester.getSize(card).height, closeTo(190, 0.1));
        final image = tester.widget<Transform>(
          find.byKey(Key('category-visual-image-$id')),
        );
        expect(image.transform.entry(0, 0), .95);
        expect(image.transform.entry(1, 1), .95);
        expect(image.alignment, Alignment.center);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text(id == 1 ? 'Women' : 'Dresses').last);
        await tester.pumpAndSettle();
      }
    },
  );
  testWidgets(
    'Categories footer always returns from a child to root after Home',
    (tester) async {
      await tester.pumpWidget(
        _app(
          _ScreenCatalogRepository(
            categoryLayout: 'visual_grid',
            gridColumns: 2,
            navigationMode: 'separate_page',
            deepTree: true,
          ),
          const CategoriesScreen(),
          shell: true,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Women').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dresses').last);
      await tester.pumpAndSettle();
      expect(find.text('Summer dresses'), findsOneWidget);
      await tester.tap(find.byKey(const Key('cms-bottom-nav-home')));
      await tester.pumpAndSettle();
      expect(find.text('Home screen'), findsOneWidget);
      await tester.tap(find.byKey(const Key('cms-bottom-nav-categories')));
      await tester.pumpAndSettle();
      expect(find.text('Women'), findsOneWidget);
      expect(find.text('Men'), findsOneWidget);
      expect(find.byKey(const Key('category-back-to-roots')), findsNothing);
      // A second tap after opening another child must also reset the local path.
      await tester.tap(find.text('Women'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cms-bottom-nav-categories')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('category-back-to-roots')), findsNothing);
    },
  );
  for (final direction in TextDirection.values) {
    for (final width in [320.0, 360.0, 390.0]) {
      testWidgets(
        'single-line category title and centered header $direction $width',
        (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            _app(
              _ScreenCatalogRepository(
                categoryLayout: 'visual_grid',
                gridColumns: 2,
                rootName: 'مستلزمات الأطفال',
                navigationMode: 'separate_page',
              ),
              const CategoriesScreen(),
              direction: direction,
              scale: 1.5,
            ),
          );
          await tester.pumpAndSettle();
          final title = find.text('مستلزمات الأطفال');
          expect(tester.widget<Text>(title).maxLines, 1);
          expect(tester.widget<Text>(title).softWrap, false);
          expect(
            find.ancestor(of: title, matching: find.byType(FittedBox)),
            findsOneWidget,
          );
          await tester.tap(title);
          await tester.pumpAndSettle();
          expect(
            tester.getCenter(find.byKey(const Key('category-level-title'))).dx,
            closeTo(width / 2, 1),
          );
          expect(find.byKey(const Key('category-view-all')), findsOneWidget);
          expect(
            tester.widget(find.byKey(const Key('category-view-all'))),
            isA<OutlinedButton>(),
          );
          await tester.tap(find.byKey(const Key('category-back-to-roots')));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('category-level-title')), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('cursor load more works without an exact page count', (
    tester,
  ) async {
    final repository = _ScreenCatalogRepository(cursor: true);
    await tester.pumpWidget(
      _app(
        repository,
        const CatalogProductListScreen(request: CatalogProductListRequest()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Cursor item 1'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Load more'), 300);
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(repository.productQueries.map((query) => query.page), [1, 2]);
    expect(find.text('Cursor item 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'saved category name spacing reduces only the band and follows children',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      double? oldBand, oldImage;
      for (final padding in [7.0, 4.0]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          _app(
            _ScreenCatalogRepository(
              categoryLayout: 'visual_grid',
              gridColumns: 2,
              nameHighlightEnabled: true,
              navigationMode: 'separate_page',
              nameVerticalPadding: padding,
              cardHeight: padding == 7 ? 190 : 184,
            ),
            const CategoriesScreen(),
          ),
        );
        await tester.pumpAndSettle();
        final band = tester
            .getSize(find.byKey(const Key('category-name-highlight-1')))
            .height;
        final image = tester
            .getSize(find.byKey(const Key('category-visual-image-1')))
            .height;
        if (padding == 7) {
          oldBand = band;
          oldImage = image;
        } else {
          expect(band, closeTo(oldBand! - 6, .01));
          expect(image, closeTo(oldImage!, .01));
          await tester.tap(find.text('Women').last);
          await tester.pumpAndSettle();
          expect(
            tester
                .getSize(find.byKey(const Key('category-name-highlight-2')))
                .height,
            band,
          );
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('square card name band is optional, full width and inherited', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _app(
        _ScreenCatalogRepository(
          categoryLayout: 'visual_grid',
          gridColumns: 2,
          nameHighlightEnabled: false,
        ),
        const CategoriesScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('category-name-highlight-1')), findsNothing);
    final cardSize = tester.getSize(
      find.byKey(const Key('category-visual-card-1')),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      _app(
        _ScreenCatalogRepository(
          categoryLayout: 'visual_grid',
          gridColumns: 2,
          nameHighlightEnabled: true,
          navigationMode: 'separate_page',
        ),
        const CategoriesScreen(),
      ),
    );
    await tester.pumpAndSettle();
    final band = find.byKey(const Key('category-name-highlight-1'));
    final card = find.byKey(const Key('category-visual-card-1'));
    expect(tester.widget<ColoredBox>(band).color, const Color(0xffe0f2ed));
    expect(tester.getSize(band).width, closeTo(tester.getSize(card).width, 1));
    expect(
      tester.getBottomLeft(band).dy,
      closeTo(tester.getBottomLeft(card).dy, 1),
    );
    expect(tester.getSize(card), cardSize);
    await tester.tap(find.text('Women').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('category-name-highlight-2')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final layout in [
    'default',
    'circular_grid',
    'compact_grid',
    'sidebar',
    'image_banner',
    'top_tabs',
    'split_rows',
    'grouped_shelves',
    'text_directory',
  ]) {
    testWidgets('name highlight remains usable in $layout on a phone', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _app(
          _ScreenCatalogRepository(
            categoryLayout: layout,
            gridColumns: 2,
            nameHighlightEnabled: true,
          ),
          const CategoriesScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox &&
              widget.key.toString().contains('category-name-highlight-'),
        ),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('square cards fill two equal columns on a phone', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _app(
        _ScreenCatalogRepository(categoryLayout: 'visual_grid', gridColumns: 2),
        const CategoriesScreen(),
      ),
    );
    await tester.pumpAndSettle();
    final first = find.byKey(const Key('category-visual-card-1'));
    final second = find.byKey(const Key('category-visual-card-3'));
    final size = tester.getSize(first);
    expect(size.width, closeTo(size.height, 1));
    expect(size.width, greaterThan(150));
    expect(tester.getTopLeft(first).dy, tester.getTopLeft(second).dy);
    expect(tester.getTopLeft(first).dx, isNot(tester.getTopLeft(second).dx));
    expect(tester.takeException(), isNull);
  });

  for (final mode in ['separate_page', 'expand_inline']) {
    testWidgets('three category levels work with $mode', (tester) async {
      await tester.pumpWidget(
        _app(
          _ScreenCatalogRepository(navigationMode: mode, deepTree: true),
          const CategoriesScreen(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Women').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dresses').last);
      await tester.pumpAndSettle();
      expect(find.text('Summer dresses'), findsOneWidget);
      if (mode == 'separate_page') {
        await tester.tap(find.byKey(const Key('category-back-to-roots')));
        await tester.pumpAndSettle();
        expect(find.text('Dresses'), findsOneWidget);
        await tester.tap(find.byKey(const Key('category-back-to-roots')));
        await tester.pumpAndSettle();
      } else {
        await tester.tap(find.text('Women').first);
        await tester.pumpAndSettle();
      }
      expect(find.text('Men'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('empty search waits for a customer query', (
    WidgetTester tester,
  ) async {
    final _ScreenCatalogRepository repository = _ScreenCatalogRepository();
    await tester.pumpWidget(_app(repository, const SearchScreen()));
    await tester.pumpAndSettle();

    expect(
      find.text('Enter a product name to start searching'),
      findsOneWidget,
    );
    expect(repository.productQueries, isEmpty);

    await tester.enterText(find.byType(TextField), 'shirt');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(repository.productQueries.single.search, 'shirt');
    expect(find.text('Shirt'), findsOneWidget);
  });

  testWidgets('categories preserve their parent-child hierarchy', (
    WidgetTester tester,
  ) async {
    final _ScreenCatalogRepository repository = _ScreenCatalogRepository();
    await tester.pumpWidget(_app(repository, const CategoriesScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Women'), findsOneWidget);
    expect(find.text('Men'), findsOneWidget);
    expect(find.text('Dresses'), findsNothing);
    final Text categoryTitle = tester.widget<Text>(
      find.byKey(const Key('category-title-1')),
    );
    final double screenWidth = MediaQuery.sizeOf(
      tester.element(find.byType(CategoriesScreen)),
    ).width;
    final double responsiveScale = (screenWidth / 390).clamp(0.82, 1.22);
    expect(categoryTitle.style?.fontSize, closeTo(20 * responsiveScale, 0.001));
    expect(categoryTitle.style?.color, const Color(0xFF123456));
    expect(
      tester.getSize(find.byKey(const Key('category-image-text-gap-1'))).width,
      closeTo(24 * responsiveScale, 0.001),
    );
    final Finder artworkFinder = find.byKey(const Key('category-artwork-1'));
    expect(tester.getSize(artworkFinder), Size.square(80 * responsiveScale));
    final Container artwork = tester.widget<Container>(artworkFinder);
    final BoxDecoration decoration = artwork.decoration! as BoxDecoration;
    final BorderRadius borderRadius = decoration.borderRadius! as BorderRadius;
    expect(borderRadius.topLeft.x, closeTo(40 * responsiveScale, 0.001));
    expect(find.byKey(const Key('categories-search-action')), findsOneWidget);

    final Container squareArtwork = tester.widget<Container>(
      find.byKey(const Key('category-artwork-3')),
    );
    final BoxDecoration squareDecoration =
        squareArtwork.decoration! as BoxDecoration;
    final BorderRadius squareRadius =
        squareDecoration.borderRadius! as BorderRadius;
    expect(squareRadius.topLeft.x, 0);

    await tester.tap(find.byKey(const Key('category-title-1')));
    await tester.pumpAndSettle();

    expect(find.text('Dresses'), findsOneWidget);
    expect(find.text('Men'), findsNothing);
    final Finder roundedArtworkFinder = find.byKey(
      const Key('category-artwork-2'),
    );
    final Container roundedArtwork = tester.widget<Container>(
      roundedArtworkFinder,
    );
    final BoxDecoration roundedDecoration =
        roundedArtwork.decoration! as BoxDecoration;
    final BorderRadius roundedRadius =
        roundedDecoration.borderRadius! as BorderRadius;
    expect(
      roundedRadius.topLeft.x,
      closeTo(68 * responsiveScale * 0.18, 0.001),
    );
    expect(find.text('8 products'), findsNothing);
    expect(find.text('5 products'), findsNothing);
    expect(find.byType(SafeArea), findsWidgets);
  });

  testWidgets('category page renders the list and grid CMS layouts', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const Map<String, Key> layouts = <String, Key>{
      'default': Key('category-layout-default'),
      'visual_grid': Key('category-layout-visual_grid'),
      'circular_grid': Key('category-layout-circular_grid'),
      'compact_grid': Key('category-layout-compact_grid'),
      'sidebar': Key('category-layout-sidebar'),
      'image_banner': Key('category-layout-image_banner'),
      'split_rows': Key('category-layout-split_rows'),
      'text_directory': Key('category-layout-text_directory'),
    };
    for (final MapEntry<String, Key> entry in layouts.entries) {
      await tester.pumpWidget(
        _app(
          _ScreenCatalogRepository(categoryLayout: entry.key),
          const CategoriesScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(entry.value), findsOneWidget, reason: entry.key);
      expect(find.text('Women'), findsWidgets, reason: entry.key);
      expect(find.text('Dresses'), findsNothing, reason: '${entry.key} roots');
      final Padding sectionSpacing = tester.widget<Padding>(
        find.byKey(const Key('category-section-layout-spacing')),
      );
      expect(sectionSpacing.padding, const EdgeInsets.only(top: 9, bottom: 10));
      final Transform sectionMerge = tester.widget<Transform>(
        find.byKey(const Key('category-section-layout-merge')),
      );
      expect(sectionMerge.transform.getTranslation().y, 1);
      await tester.tap(find.text('Women').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Dresses'),
        findsWidgets,
        reason: '${entry.key} children',
      );
      expect(
        find.text('Men'),
        findsNothing,
        reason: '${entry.key} children only',
      );
      expect(find.byKey(const Key('category-back-to-roots')), findsOneWidget);
      await tester.tap(find.byKey(const Key('category-back-to-roots')));
      await tester.pumpAndSettle();
      expect(
        find.text('Men'),
        findsOneWidget,
        reason: '${entry.key} back to roots',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  for (final layout in ['top_tabs', 'grouped_shelves']) {
    for (final mode in ['separate_page', 'expand_inline']) {
      testWidgets('$layout preserves nested navigation with $mode', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          _app(
            _ScreenCatalogRepository(
              categoryLayout: layout,
              navigationMode: mode,
              gridColumns: 2,
              deepTree: true,
            ),
            const CategoriesScreen(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(Key('category-layout-$layout')), findsOneWidget);
        expect(find.text('Dresses'), findsOneWidget);
        await tester.tap(find.text('Dresses'));
        await tester.pumpAndSettle();
        expect(find.text('Summer dresses'), findsOneWidget);
        if (mode == 'separate_page') {
          await tester.tap(find.byKey(const Key('category-back-to-roots')));
          await tester.pumpAndSettle();
          expect(find.text('Dresses'), findsWidgets);
        }
        if (layout == 'top_tabs') {
          await tester.tap(find.byKey(const Key('category-tab-3')));
          await tester.pumpAndSettle();
          expect(find.text('Dresses'), findsNothing);
          expect(find.byKey(const Key('category-back-to-roots')), findsNothing);
          await tester.tap(find.byKey(const Key('category-tab-1')));
          await tester.pumpAndSettle();
          expect(find.text('Dresses'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('curated layouts fit a narrow phone and larger text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final layout in [
      'top_tabs',
      'grouped_shelves',
      'split_rows',
      'text_directory',
    ]) {
      await tester.pumpWidget(
        _app(
          _ScreenCatalogRepository(categoryLayout: layout, gridColumns: 2),
          const MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: CategoriesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(Key('category-layout-$layout')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: layout);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('category layouts are distinct and expand children in place', (
    WidgetTester tester,
  ) async {
    const Map<String, Key> layoutSurfaces = <String, Key>{
      'visual_grid': Key('category-visual-card-1'),
      'circular_grid': Key('category-circular-card-1'),
      'compact_grid': Key('category-compact-card-1'),
      'image_banner': Key('category-banner-card-1'),
    };
    for (final MapEntry<String, Key> entry in layoutSurfaces.entries) {
      await tester.pumpWidget(
        _app(
          _ScreenCatalogRepository(
            categoryLayout: entry.key,
            navigationMode: 'expand_inline',
          ),
          const CategoriesScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(entry.value), findsOneWidget, reason: entry.key);
      expect(find.text('Dresses'), findsNothing, reason: entry.key);
      await tester.tap(find.byKey(const Key('category-expand-1')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('category-inline-panel-1')),
        findsOneWidget,
        reason: entry.key,
      );
      expect(find.text('Dresses'), findsOneWidget, reason: entry.key);
      final sibling = find.text('Men');
      final scrollable = find
          .descendant(
            of: find.byKey(Key('category-layout-${entry.key}')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(sibling, 140, scrollable: scrollable);
      await tester.pumpAndSettle();
      expect(sibling, findsOneWidget, reason: entry.key);
      await tester.pumpWidget(const SizedBox.shrink());
    }

    await tester.pumpWidget(
      _app(
        _ScreenCatalogRepository(
          categoryLayout: 'default',
          navigationMode: 'expand_inline',
        ),
        const CategoriesScreen(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('category-expand-1')));
    await tester.pumpAndSettle();
    expect(find.text('Dresses'), findsOneWidget);
    expect(find.text('Men'), findsOneWidget);

    await tester.pumpWidget(
      _app(
        _ScreenCatalogRepository(
          categoryLayout: 'sidebar',
          navigationMode: 'expand_inline',
        ),
        const CategoriesScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('category-sidebar-rail')), findsOneWidget);
    expect(find.byKey(const Key('category-sidebar-detail')), findsOneWidget);
    expect(find.text('Dresses'), findsOneWidget);
    await tester.tap(find.byKey(const Key('category-sidebar-root-3')));
    await tester.pumpAndSettle();
    expect(find.text('Dresses'), findsNothing);
    expect(find.text('Products in 3'), findsOneWidget);
  });

  testWidgets('product list uses three controls without a duplicate search', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final _ScreenCatalogRepository repository = _ScreenCatalogRepository();
    await tester.pumpWidget(
      _app(
        repository,
        const CatalogProductListScreen(
          request: CatalogProductListRequest(title: 'Shoes'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
    expect(find.text('1 product'), findsNothing);
    expect(find.byType(CmsPageAppBar), findsOneWidget);
    expect(find.byKey(const Key('commerce-app-bar-title')), findsOneWidget);
    expect(find.text('Shoes'), findsOneWidget);
    expect(find.byKey(const Key('catalog-filter-button')), findsOneWidget);
    expect(find.byKey(const Key('catalog-size-button')), findsOneWidget);
    expect(find.byKey(const Key('catalog-sort-button')), findsOneWidget);
    final SliverPadding gridPadding = tester.widget<SliverPadding>(
      find.byKey(const Key('catalog-product-grid-padding')),
    );
    expect(gridPadding.padding.resolve(TextDirection.ltr).top, 0);
    final SliverPersistentHeader toolbar = tester
        .widget<SliverPersistentHeader>(find.byType(SliverPersistentHeader));
    expect(toolbar.pinned, isTrue);

    await tester.tap(find.byKey(const Key('catalog-size-button')));
    await tester.pumpAndSettle();
    expect(find.text('Choose a size'), findsOneWidget);
    expect(find.text('Small'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reopened size filter keeps other choices and highlights applied sizes',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const small = CatalogSizeOption(
        taxonomy: 'pa_size',
        term: 's',
        label: 'Small',
      );
      const large = CatalogSizeOption(
        taxonomy: 'pa_size',
        term: 'l',
        label: 'Large',
      );
      const medium = CatalogSizeOption(
        taxonomy: 'pa_size',
        term: 'm',
        label: 'Medium',
      );
      final refreshed = Completer<CatalogFilterData>();
      var calls = 0;
      final repository = _ScreenCatalogRepository(
        filterData: (_) => ++calls == 1
            ? Future.value(
                const CatalogFilterData(availableSizes: [small, large]),
              )
            : refreshed.future,
      );
      await tester.pumpWidget(
        _app(
          repository,
          const CatalogProductListScreen(
            request: CatalogProductListRequest(title: 'Shoes'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.byKey(const Key('catalog-size-button'));
      final smallChip = find.byKey(const Key('catalog-size-pa_size-s'));
      final largeChip = find.byKey(const Key('catalog-size-pa_size-l'));
      final mediumChip = find.byKey(const Key('catalog-size-pa_size-m'));
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(smallChip);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('catalog-size-apply')));
      await tester.pumpAndSettle();

      expect(repository.productQueries.last.attributes.single.terms, ['s']);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(smallChip).selected, isTrue);
      expect(tester.widget<FilterChip>(largeChip).selected, isFalse);
      await tester.tap(largeChip);
      await tester.pumpAndSettle();

      refreshed.complete(
        const CatalogFilterData(availableSizes: [small, medium]),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(smallChip).selected, isTrue);
      expect(tester.widget<FilterChip>(largeChip).selected, isTrue);
      expect(tester.widget<FilterChip>(mediumChip).selected, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('search action opens a focused overlay on the current screen', (
    WidgetTester tester,
  ) async {
    final _ScreenCatalogRepository repository = _ScreenCatalogRepository();
    await tester.pumpWidget(
      _app(
        repository,
        const CatalogProductListScreen(
          request: CatalogProductListRequest(title: 'Shoes'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();

    expect(find.byType(CatalogProductListScreen), findsOneWidget);
    expect(
      find.byKey(const Key('catalog-search-overlay-field')),
      findsOneWidget,
    );
    final TextField field = tester.widget<TextField>(
      find.byKey(const Key('catalog-search-overlay-field')),
    );
    expect(field.autofocus, isTrue);
    expect(
      tester
          .getSize(find.byKey(const Key('catalog-search-field-frame')))
          .height,
      48,
    );
    expect(find.byType(BottomSheet), findsNothing);
    expect(
      tester.getTopLeft(find.byKey(const Key('catalog-search-top-overlay'))).dy,
      lessThan(160),
    );
  });
}

Widget _app(
  CatalogRepository repository,
  Widget home, {
  bool shell = false,
  TextDirection? direction,
  double scale = 1,
  bool realCatalog = false,
  String? catalogToolbarStyle,
}) {
  return ProviderScope(
    overrides: [
      catalogRepositoryProvider.overrideWithValue(repository),
      // The toolbar preloads its own directory, independent of catalog reads.
      catalogFilterBrandsProvider.overrideWith((_) async => const []),
      homeLayoutProvider.overrideWith((ref,locale) async => HomeLayout(version:1,page:'home',locale:locale,updatedAt:DateTime(2026),blocks:[
        HomeBlockModel.fromJson({'id':'banner','type':'promo_strip','enabled':true,'data':{'text':'Welcome to our store','background_color':'#FFFFFF','text_color':'#111111'}}),
        HomeBlockModel.fromJson({'id':'products','type':'product_grid','enabled':true,'data':{'title':'Products','columns':2,'limit':6,'quick_add_enabled':false,'show_wishlist':false,'items': [for(var i=1;i<=6;i++) {'id':i,'name':'Baby clothes','image_url':'','price':'320','currency_code':'EGP','currency_symbol':'EGP'}]}}),
      ])),
      cartBadgeCountProvider.overrideWithValue(0),
      // These renderer fixtures carry presentation settings on their category
      // records. Do not require a compiled merchant design or a live CMS read.
      // Saved-design validation and platform binding have their own contracts.
      portableAppDesign58Provider.overrideWithValue(null),
      cmsPageLayoutProvider.overrideWith((ref, page) async {
        final base = CmsPageLayout.fallback(page);
        if (page == 'catalog' && catalogToolbarStyle != null) {
          return CmsPageLayout(
            page: page,
            header: base.header,
            footer: base.footer,
            elements: base.elements
                .map(
                  (e) => CmsPageComponent(
                    id: e.id,
                    type: e.type,
                    enabled: e.enabled,
                    settings: {
                      ...e.settings,
                      if (e.type == 'filter_bar') ...{
                        'button_style': catalogToolbarStyle,
                        'filter_size': true,
                        'filter_color': true,
                      },
                    },
                  ),
                )
                .toList(),
          );
        }
        if (repository is! _ScreenCatalogRepository ||
            repository.nameHighlightEnabled == null) {
          return base;
        }
        // Exercise the saved general settings path, shared by all platforms,
        // rather than assigning presentation only to a fixture's parent node.
        return CmsPageLayout(
          page: page,
          header: base.header,
          footer: base.footer,
          elements: base.elements,
          settings: {
            'category_general': {
              'category_layout': repository.categoryLayout,
              'navigation_mode': repository.navigationMode,
              'root_view_all_mode': repository.rootViewAllMode,
              'view_all_style': repository.viewAllStyle,
              'grid_columns': repository.gridColumns,
              'card_gap': 12,
              'card_height': repository.cardHeight,
              'image_scale': repository.imageScale * 100,
              'name_highlight_enabled': repository.nameHighlightEnabled!
                  ? '1'
                  : '0',
              'name_highlight_color': '#E0F2ED',
              'name_vertical_padding': repository.nameVerticalPadding,
            },
          },
        );
      }),
    ],
    child: MaterialApp.router(
      locale: const Locale('en'),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: Directionality(
          textDirection: direction ?? TextDirection.ltr,
          child: child!,
        ),
      ),
      routerConfig: GoRouter(
        initialLocation: shell ? '/categories' : '/',
        routes: [
          if (shell)
            StatefulShellRoute.indexedStack(
              builder: (context, state, navigationShell) =>
                  MainShell(navigationShell: navigationShell),
              branches: [
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/home',
                      builder: (_, _) =>
                          const Scaffold(body: Text('Home screen')),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(path: '/categories', builder: (_, _) => home),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/wishlist',
                      builder: (_, _) => const Scaffold(),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/account',
                      builder: (_, _) => const Scaffold(),
                    ),
                  ],
                ),
              ],
            )
          else
            GoRoute(path: '/', builder: (context, state) => home),
          GoRoute(
            path: '/products',
            builder: (context, state) =>
                const Scaffold(body: Text('All products')),
          ),
          GoRoute(
            path: '/categories/:id',
            builder: (context, state) => realCatalog
                ? CatalogProductListScreen(
                    request: CatalogProductListRequest(
                      categoryId: int.parse(state.pathParameters['id']!),
                      title: state.uri.queryParameters['name'] ?? '',
                    ),
                  )
                : Scaffold(
                    body: Text('Products in ${state.pathParameters['id']}'),
                  ),
          ),
        ],
      ),
    ),
  );
}

class _DelayedSizeRepository extends _ScreenCatalogRepository {
  final filtered = Completer<CatalogPage<CatalogProduct>>();

  @override
  Future<CatalogPage<CatalogProduct>> getProducts(CatalogProductQuery query) {
    if (query.attributes.isEmpty) return super.getProducts(query);
    productQueries.add(query);
    if (!filtered.isCompleted) return filtered.future;
    return Future.value(
      CatalogPage<CatalogProduct>(
        items: const [],
        page: query.page,
        perPage: query.perPage,
        totalItems: 0,
        totalPages: 0,
      ),
    );
  }
}

class _ScreenCatalogRepository implements CatalogRepository {
  _ScreenCatalogRepository({
    this.productsReady,
    this.filterData,
    this.categoriesReady,
    this.categoryLayout = 'default',
    this.emptyProducts = false,
    this.rootName = 'Women',
    this.navigationMode = 'drilldown',
    this.rootViewAllMode = 'hidden',
    this.viewAllStyle = 'outline',
    this.gridColumns = 4,
    this.deepTree = false,
    this.inlineSiblings = false,
    this.nameHighlightEnabled,
    this.nameVerticalPadding = 7,
    this.cursor = false,
    this.cardHeight = 0,
    this.imageScale = 1,
    this.rootImage,
    this.additionalRoots = 0,
  });

  final Future<void>? productsReady;
  final Future<CatalogFilterData> Function(CatalogProductQuery)? filterData;
  final Future<void>? categoriesReady;
  final String categoryLayout;
  final bool emptyProducts;
  final String rootName;
  final String navigationMode;
  final String rootViewAllMode;
  final String viewAllStyle;
  final int gridColumns;
  final bool deepTree;
  final bool inlineSiblings;
  final bool? nameHighlightEnabled;
  final double nameVerticalPadding;
  final bool cursor;
  final double cardHeight;
  final double imageScale;
  final CatalogImage? rootImage;
  final int additionalRoots;
  final List<CatalogProductQuery> productQueries = <CatalogProductQuery>[];

  @override
  Future<CatalogPage<CatalogProduct>> getProducts(
    CatalogProductQuery query,
  ) async {
    await productsReady;
    productQueries.add(query);
    if (cursor) {
      return CatalogPage<CatalogProduct>(
        items: [
          CatalogProduct(
            id: query.page,
            name: 'Cursor item ${query.page}',
            slug: 'cursor-${query.page}',
            type: 'simple',
            isInStock: true,
            prices: const CatalogMoney(
              currencyCode: 'USD',
              currencySymbol: r'$',
              currencyMinorUnit: 2,
              priceMinor: '1999',
            ),
          ),
        ],
        page: query.page,
        perPage: query.perPage,
        totalItems: null,
        totalPages: null,
        cursorPagination: true,
        cursorHasNextPage: query.page == 1,
      );
    }
    final List<CatalogProduct> products = <CatalogProduct>[
      const CatalogProduct(
        id: 10,
        name: 'Shirt',
        slug: 'shirt',
        type: 'simple',
        isInStock: true,
        prices: CatalogMoney(
          currencyCode: 'USD',
          currencySymbol: r'$',
          currencyMinorUnit: 2,
          priceMinor: '1999',
        ),
        attributes: <CatalogProductAttribute>[
          CatalogProductAttribute(
            id: 1,
            name: 'Size',
            taxonomy: 'pa_size',
            hasVariations: true,
            terms: <CatalogAttributeTerm>[
              CatalogAttributeTerm(id: 1, name: 'Small', slug: 's'),
            ],
          ),
        ],
      ),
    ];
    return CatalogPage<CatalogProduct>(
      items: emptyProducts ? [] : products,
      page: query.page,
      perPage: query.perPage,
      totalItems: products.length,
      totalPages: products.isEmpty ? 0 : 1,
    );
  }

  @override
  Future<CatalogPage<CatalogCategory>> getCategories(
    CatalogCategoryQuery query,
  ) async {
    await categoriesReady;
    return CatalogPage<CatalogCategory>(
      items: <CatalogCategory>[
        CatalogCategory(
          id: 1,
          name: rootName,
          image: rootImage,
          slug: 'women',
          count: 8,
          imageSize: 80,
          imageShape: 'circle',
          imageTextGap: 24,
          fontSize: 20,
          fontColor: '#123456',
          nameHighlightEnabled: nameHighlightEnabled ?? false,
          nameHighlightColor: '#E0F2ED',
          fontWeight: 600,
          textAlign: 'center',
          lineHeight: 1.4,
          categoryLayout: categoryLayout,
          navigationMode: navigationMode,
          gridColumns: gridColumns,
          cardRadius: 20,
          cardHeight: cardHeight,
          imageScale: imageScale,
          cardGap: 12,
          marginTop: 7,
          marginBottom: 8,
          spaceUp: 9,
          spaceDown: 10,
        ),
        CatalogCategory(

          id: 2,
          name: 'Dresses',
          slug: 'dresses',
          parentId: 1,
          count: 5,
        ),
        CatalogCategory(
          id: 3,
          name: 'Men',
          slug: 'men',
          count: 3,
          imageSize: 64,
          imageShape: 'square',
        ),
        for (int i = 0; i < additionalRoots; i++)
          CatalogCategory(id: 100 + i, name: 'Root $i', slug: 'root-$i', count: 1),
        if (deepTree)
          const CatalogCategory(
            id: 4,
            name: 'Summer dresses',
            slug: 'summer',
            parentId: 2,
          ),
        if (inlineSiblings) ...[
          const CatalogCategory(
            id: 6,
            name: 'Winter dresses',
            slug: 'winter',
            parentId: 2,
          ),
          const CatalogCategory(
            id: 7,
            name: 'Autumn dresses',
            slug: 'autumn',
            parentId: 2,
          ),
          const CatalogCategory(
            id: 8,
            name: 'Trousers',
            slug: 'trousers',
            parentId: 2,
          ),
        ],
      ],
      page: query.page,
      perPage: query.perPage,
      totalItems: (deepTree ? 4 : 3) + (inlineSiblings ? 3 : 0) + additionalRoots,
      totalPages: 1,
    );
  }

  @override
  Future<CatalogFilterData> getFilterData(
    CatalogProductQuery query, {
    Iterable<String> attributeTaxonomies = const <String>[],
  }) async {
    final loader = filterData;
    return loader != null ? loader(query) : const CatalogFilterData();
  }

  @override
  Future<CatalogProduct> getProduct(int productId) {
    throw UnimplementedError();
  }

  @override
  Future<List<CatalogVariation>> getVariations(int productId) async {
    return const <CatalogVariation>[];
  }
}
