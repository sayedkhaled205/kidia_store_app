import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/app/main_shell.dart';
import 'package:mobishop_store_app/core/app_design/application_identity_provider58.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/categories/presentation/categories_screen.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/cms_page_chrome.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/preview_edit_region.dart';

Future<void> _clickPencil(WidgetTester tester, Offset center) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  await mouse.moveTo(center);
  await tester.pump();
  final pencil = find.byKey(const Key('preview-edit-button'));
  expect(tester.getRect(pencil).contains(center), isFalse);
  final edit = tester.getCenter(pencil);
  await mouse.moveTo(edit);
  await tester.pump();
  await mouse.down(edit);
  await mouse.up();
  await tester.pump();
  await mouse.removePointer();
  await tester.pump();
}

void main() {
  testWidgets('pencil leaves adjacent toolbar buttons usable', (tester) async {
    if (!AppConfig.isCmsPreview) return;
    await tester.pumpWidget(
      MaterialApp(
        home: PreviewEditInspector(
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 0, 0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final id in ['settings', 'language', 'cart'])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: PreviewEditRegion(
                        page: 'account',
                        target: 'header',
                        item: id,
                        child: ColoredBox(
                          color: Colors.white,
                          child: SizedBox.square(key: Key(id), dimension: 40),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byKey(const Key('language'))));
    await tester.pump();
    final pencil = tester.getRect(find.byKey(const Key('preview-edit-button')));
    for (final id in ['settings', 'language', 'cart']) {
      expect(pencil.contains(tester.getCenter(find.byKey(Key(id)))), isFalse);
    }
    await mouse.removePointer();
    await tester.pump();
  });

  testWidgets(
    'real footer opens tile settings and still changes pages from its center',
    (tester) async {
      if (!AppConfig.isCmsPreview) return;
      SharedPreferences.setMockInitialValues({});
      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) => MainShell(navigationShell: shell),
            branches: [
              for (final path in [
                '/home',
                '/categories',
                '/wishlist',
                '/account',
              ])
                StatefulShellBranch(
                  routes: [
                    GoRoute(path: path, builder: (_, _) => const SizedBox()),
                  ],
                ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      final edits = <PreviewEditSelection>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            applicationIdentity58Provider.overrideWithValue(null),
            cmsPageLayoutProvider.overrideWith(
              (ref, page) async => CmsPageLayout.fallback(page),
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            builder: (_, child) =>
                PreviewEditInspector(onEdit: edits.add, child: child!),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final categories = find.byKey(const Key('cms-bottom-nav-categories'));
      await _clickPencil(tester, tester.getCenter(categories));
      expect(edits.single.page, 'home');
      expect(edits.single.target, 'footer');
      expect(edits.single.item, 'categories');
      expect(router.routeInformationProvider.value.uri.path, '/home');
      await tester.tap(categories);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/categories');
      await _clickPencil(
        tester,
        tester.getCenter(find.byKey(const Key('cms-bottom-nav-home'))),
      );
      expect(edits.last.page, 'category');
      expect(edits.last.item, 'home');
    },
  );

  testWidgets(
    'home shortcut selects the specific repeatable row inside its block',
    (tester) async {
      if (!AppConfig.isCmsPreview) return;
      final edits = <PreviewEditSelection>[];
      final actions = <HomeAction>[];
      await tester.pumpWidget(
        MaterialApp(
          home: PreviewEditInspector(
            onEdit: edits.add,
            child: Scaffold(
              body: QuickLinksBlockWidget(
                block: const QuickLinksBlock(
                  id: 'links-44',
                  enabled: true,
                  title: null,
                  subtitle: null,
                  layout: 'service',
                  columns: 2,
                  imageShape: 'circle',
                  itemSize: 64,
                  gap: 12,
                  showLabels: true,
                  labelColor: '#111111',
                  labelSize: 12,
                  items: [
                    QuickLinkItem(
                      id: 'one',
                      label: 'First',
                      imageUrl: '',
                      subtitle: null,
                      action: null,
                    ),
                    QuickLinkItem(
                      id: 'two',
                      label: 'Second',
                      imageUrl: '',
                      subtitle: null,
                      action: HomeAction(type: 'category', value: '17'),
                    ),
                  ],
                ),
                onAction: actions.add,
              ),
            ),
          ),
        ),
      );
      final second = find.text('Second');
      await _clickPencil(tester, tester.getCenter(second));
      expect(edits.single.target, 'links-44');
      expect(edits.single.item, 'row_1');
      expect(actions, isEmpty);
      await tester.tap(second);
      expect(actions.single.value, '17');
    },
  );

  testWidgets('scrolled blocks keep their edit outline below fixed toolbar', (
    tester,
  ) async {
    if (!AppConfig.isCmsPreview) return;
    final scroll = ScrollController(initialScrollOffset: 170);
    addTearDown(scroll.dispose);
    final edits = <PreviewEditSelection>[];
    await tester.pumpWidget(
      MaterialApp(
        home: PreviewEditInspector(
          onEdit: edits.add,
          child: Scaffold(
            appBar: AppBar(title: const Text('Fixed toolbar')),
            body: ListView(
              controller: scroll,
              children: const [
                PreviewEditRegion(
                  page: 'home',
                  target: 'long-feed',
                  child: SizedBox(height: 1500),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(const Offset(200, 200));
    await tester.pump();
    expect(
      tester.getRect(find.byKey(const Key('preview-edit-button'))).top,
      tester.getRect(find.byType(ListView)).top,
    );
    await mouse.removePointer();
  });

  testWidgets('thin dividers and small titles stay editable', (tester) async {
    if (!AppConfig.isCmsPreview) return;
    final edits = <PreviewEditSelection>[];
    await tester.pumpWidget(
      MaterialApp(
        home: PreviewEditInspector(
          onEdit: edits.add,
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PreviewEditRegion(
                page: 'home',
                target: 'divider',
                child: SizedBox(width: 250, height: 2, key: Key('thin-line')),
              ),
              PreviewEditRegion(
                page: 'catalog',
                target: 'header',
                item: 'title',
                child: SizedBox(width: 40, height: 15, key: Key('tiny-title')),
              ),
            ],
          ),
        ),
      ),
    );
    await _clickPencil(
      tester,
      tester.getCenter(find.byKey(const Key('thin-line'))),
    );
    await _clickPencil(
      tester,
      tester.getCenter(find.byKey(const Key('tiny-title'))),
    );
    expect(edits.first.target, 'divider');
    expect(edits.last.item, 'title');
  });

  testWidgets('category rail edits by ID without selecting a category', (
    tester,
  ) async {
    if (!AppConfig.isCmsPreview) return;
    final edits = <PreviewEditSelection>[];
    int? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: PreviewEditInspector(
          onEdit: edits.add,
          child: Scaffold(
            body: CategoryProductsCards(
              categories: const [
                CatalogCategory(id: 18, name: 'Same', slug: 'a'),
                CatalogCategory(id: 67, name: 'Same', slug: 'b'),
              ],
              onSelected: (category) => opened = category.id,
            ),
          ),
        ),
      ),
    );
    final second = find.byKey(const Key('category-products-card-67'));
    await _clickPencil(tester, tester.getCenter(second));
    expect(edits.single.page, 'category');
    expect(edits.single.target, 'category');
    expect(edits.single.item, '67');
    expect(opened, isNull);
    await tester.tap(second);
    expect(opened, 67);
  });

  testWidgets('both home search layouts open search bar settings', (
    tester,
  ) async {
    if (!AppConfig.isCmsPreview) return;
    final edits = <PreviewEditSelection>[];
    for (final smooth in [true, false]) {
      final layout = CmsPageLayout.fallback('home');
      layout.header.settings['collapse_on_scroll'] = smooth;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [cartBadgeCountProvider.overrideWithValue(0)],
          child: MaterialApp(
            home: PreviewEditInspector(
              onEdit: edits.add,
              child: CmsPageScaffold(
                key: ValueKey(smooth),
                layout: layout,
                defaultTitle: 'Home',
                body: const SizedBox(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _clickPencil(
        tester,
        tester.getCenter(find.text('Search products')),
      );
      expect(edits.last.page, 'home');
      expect(edits.last.target, 'header');
      expect(edits.last.item, 'search_bar');
    }
    expect(edits, hasLength(2));
  });

  testWidgets(
    'small header icons keep their center tap, even at viewport edges',
    (tester) async {
      if (!AppConfig.isCmsPreview) return;
      for (final alignment in [
        Alignment.topLeft,
        Alignment.topRight,
        Alignment.bottomLeft,
        Alignment.bottomRight,
        Alignment.center,
      ]) {
        for (final size in [28.0, 40.0, 50.0]) {
          var taps = 0;
          final edits = <PreviewEditSelection>[];
          await tester.pumpWidget(
            MaterialApp(
              home: PreviewEditInspector(
                key: UniqueKey(),
                onEdit: edits.add,
                child: Align(
                  alignment: alignment,
                  child: PreviewEditRegion(
                    page: 'product',
                    target: 'header',
                    item: 'back',
                    child: SizedBox(
                      width: size,
                      height: size,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => taps++,
                        child: const Icon(Icons.arrow_back),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          final mouse = await tester.createGesture(
            kind: PointerDeviceKind.mouse,
          );
          final center = tester.getCenter(find.byIcon(Icons.arrow_back));
          await mouse.addPointer(location: center);
          await mouse.moveTo(center);
          await tester.pump();
          final button = find.byKey(const Key('preview-edit-button'));
          expect(tester.getRect(button).contains(center), isFalse);
          await mouse.down(center);
          await mouse.up();
          await tester.pump();
          expect(taps, 1);
          expect(edits, isEmpty);
          final corner = tester.getCenter(button);
          await mouse.moveTo(corner);
          await tester.pump();
          await mouse.down(corner);
          await mouse.up();
          await tester.pump();
          expect(edits.single.item, 'back');
          expect(taps, 1);
          await mouse.removePointer();
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets(
    'fast movement from a pencil selects the next section immediately',
    (tester) async {
      if (!AppConfig.isCmsPreview) return;
      final edits = <PreviewEditSelection>[];
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) =>
              PreviewEditInspector(onEdit: edits.add, child: child!),
          home: Scaffold(
            body: Column(
              children: [
                for (final id in ['first', 'second', 'third'])
                  PreviewEditRegion(
                    page: 'home',
                    target: id,
                    child: SizedBox(
                      width: 250,
                      height: 150,
                      child: Center(child: Text(id)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      for (final id in ['first', 'second', 'third', 'first']) {
        await mouse.moveTo(tester.getCenter(find.text(id)));
        await tester.pump();
        final button = tester.getCenter(
          find.byKey(const Key('preview-edit-button')),
        );
        await mouse.moveTo(button);
        await tester.pump(const Duration(seconds: 1));
        await mouse.down(button);
        await mouse.up();
        await tester.pump();
        expect(edits.last.target, id);
        expect(tester.takeException(), isNull);
      }
      await mouse.removePointer();
    },
  );

  testWidgets(
    'hover outlines exact region; center taps operate, corner edits',
    (tester) async {
      var taps = 0;
      final edits = <PreviewEditSelection>[];
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) =>
              PreviewEditInspector(onEdit: edits.add, child: child!),
          home: Scaffold(
            body: Center(
              child: PreviewEditRegion(
                page: 'home',
                target: 'new-arrivals-19',
                child: SizedBox(
                  width: 250,
                  height: 160,
                  child: GestureDetector(
                    onTap: () => taps++,
                    behavior: HitTestBehavior.opaque,
                    child: const Center(child: Text('Open product')),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      if (!AppConfig.isCmsPreview) {
        expect(find.byKey(const Key('preview-edit-button')), findsNothing);
        return;
      }
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.text('Open product')));
      await tester.pump();
      expect(find.byKey(const Key('preview-edit-outline')), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const Key('preview-edit-outline'))),
        const Size(250, 160),
      );
      await mouse.down(tester.getCenter(find.text('Open product')));
      await mouse.up();
      await tester.pump();
      expect(taps, 1);
      expect(edits, isEmpty);
      final button = tester.getCenter(
        find.byKey(const Key('preview-edit-button')),
      );
      await mouse.moveTo(button);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      await mouse.down(button);
      await mouse.up();
      await tester.pump();
      expect(taps, 1);
      expect(edits.single.page, 'home');
      expect(edits.single.target, 'new-arrivals-19');
      await mouse.removePointer();
      await tester.pump();
      expect(find.byKey(const Key('preview-edit-outline')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'nested header item selects its own controls and native rendering is unchanged',
    (tester) async {
      final edits = <PreviewEditSelection>[];
      await tester.pumpWidget(
        MaterialApp(
          home: PreviewEditInspector(
            onEdit: edits.add,
            child: PreviewEditScope(
              page: 'category',
              child: Scaffold(
                body: Center(
                  child: PreviewEditRegion(
                    target: 'header',
                    child: SizedBox(
                      width: 300,
                      height: 70,
                      child: Center(
                        child: PreviewEditRegion(
                          target: 'header',
                          item: 'cart',
                          child: SizedBox(
                            width: 50,
                            height: 50,
                            child: IconButton(
                              onPressed: () {},
                              icon: const Icon(Icons.shopping_bag_outlined),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(
        tester.getCenter(find.byIcon(Icons.shopping_bag_outlined)),
      );
      await tester.pump();
      if (!AppConfig.isCmsPreview) {
        expect(find.byKey(const Key('preview-edit-outline')), findsNothing);
      } else {
        expect(
          tester.getSize(find.byKey(const Key('preview-edit-outline'))),
          const Size(50, 50),
        );
        final button = tester.getCenter(
          find.byKey(const Key('preview-edit-button')),
        );
        await mouse.moveTo(button);
        await tester.pump();
        await mouse.down(button);
        await mouse.up();
        await tester.pump();
        expect(edits.single.page, 'category');
        expect(edits.single.item, 'cart');
      }
      await mouse.removePointer();
    },
  );

  testWidgets(
    'long section has visible corner; scrolling updates hover and route removal is safe',
    (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: PreviewEditInspector(
            child: Scaffold(
              body: ListView(
                controller: scroll,
                children: [
                  PreviewEditRegion(
                    page: 'home',
                    target: 'long-feed',
                    child: Container(height: 1500, color: Colors.white),
                  ),
                  PreviewEditRegion(
                    page: 'home',
                    target: 'second-feed',
                    child: Container(height: 700, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(const Offset(200, 200));
      await tester.pump();
      if (AppConfig.isCmsPreview) {
        expect(
          tester.getRect(find.byKey(const Key('preview-edit-outline'))).bottom,
          600,
        );
        scroll.jumpTo(1550);
        await tester.pump();
        await tester.pump();
        expect(
          tester.getRect(find.byKey(const Key('preview-edit-outline'))).top,
          0,
        );
      }
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await mouse.removePointer();
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
}
