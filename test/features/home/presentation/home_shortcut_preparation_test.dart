import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_design_bundle58.dart';
import 'package:mobishop_store_app/core/app_design/app_design_providers58.dart';
import 'package:mobishop_store_app/core/app_design/application_identity_provider58.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/core/live_updates/native_live_updates_host.dart';
import 'package:mobishop_store_app/core/live_updates/store_change_transport.dart';
import 'package:mobishop_store_app/core/live_updates/store_live_updates.dart';
import 'package:mobishop_store_app/core/network/public_catalog_cache.dart';
import 'package:mobishop_store_app/core/network/store_api_client.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/catalog/data/datasources/catalog_remote_data_source.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_category_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_layout.dart';
import 'package:mobishop_store_app/features/home/presentation/pages/home_page.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _origin = 'https://kidiastore.com';

class _Design extends Fake implements AppDesignBundle58 {
  _Design({this.withChildren = false});
  final bool withChildren;
  @override
  CommercePlatform get platform => CommercePlatform.wooCommerce;
  @override
  Uri get storeOrigin => Uri.parse(_origin);
  @override
  CmsPageLayout pageLayout(String page) {
    if (withChildren && page == 'category') {
      return CmsPageLayout.fromJson({
        'page': page,
        'settings': {
          'category_general': {'navigation_mode': 'products_with_children'},
        },
      });
    }
    if (withChildren && page == 'catalog') {
      return CmsPageLayout.fromJson({
        'page': page,
        'elements': [
          {
            'id': 'product_grid',
            'settings': {'products_per_page': 12},
          },
        ],
      });
    }
    return CmsPageLayout.fallback(page);
  }
}

class _Catalog implements StoreApiClient, StoreChangeTransport {
  final check = Completer<StoreRevisionSnapshot>();
  int checks = 0;
  final lists = <Map<String, dynamic>>[];
  final paths = <String>[];

  @override
  Future<StoreRevisionSnapshot> readRevisions({String? sessionToken}) {
    checks++;
    return check.future;
  }

  @override
  Future<StoreApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    lists.add({...?queryParameters});
    paths.add(path);
    return const StoreApiResponse(statusCode: 200, data: []);
  }
}

const _strip = QuickLinksBlock(
  id: 'visible',
  enabled: true,
  title: null,
  subtitle: null,
  layout: 'grid',
  columns: 1,
  imageShape: 'circle',
  itemSize: 56,
  gap: 8,
  showLabels: true,
  labelColor: '#111111',
  labelSize: 12,
  items: [
    QuickLinkItem(
      id: 'first',
      imageUrl: '',
      label: 'Browse',
      subtitle: null,
      action: HomeAction(type: 'category', value: '87'),
    ),
  ],
);

void main() {
  for (final cover in ['none', 'permission', 'dialog']) {
    testWidgets('cold carousel joins products and rail, cover $cover', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final design = _Design(withChildren: true);
      final catalog = _Catalog();
      final cache = PublicCatalogCache(
        catalog,
        store: _origin,
        now: tester.binding.clock.now,
      );
      final home = Completer<HomeLayout>();
      final container = ProviderContainer(
        overrides: [
          applicationIdentity58Provider.overrideWithValue(null),
          portableAppDesign58Provider.overrideWithValue(design),
          cartBadgeCountProvider.overrideWithValue(0),
          catalogStoreApiClientProvider.overrideWithValue(cache),
          homeLayoutProvider.overrideWith((ref, locale) {
            ref.watch(catalogStoreApiClientProvider);
            return home.future;
          }),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: HomePage()),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(catalog.paths, isEmpty);
      home.complete(
        HomeLayout(
          version: 1,
          page: 'home',
          locale: 'en',
          updatedAt: DateTime(2026),
          catalogDesignIdentity: design,
          blocks: [
            QuickLinksBlock(
              id: 'visible',
              enabled: true,
              title: null,
              subtitle: null,
              layout: 'carousel',
              columns: 4,
              imageShape: 'square',
              itemSize: 105,
              gap: 0,
              showLabels: false,
              labelColor: '#111111',
              labelSize: 20,
              items: [
                for (final id in [30, 64, 16, 17])
                  QuickLinkItem(
                    id: '$id',
                    imageUrl: '',
                    label: 'Category $id',
                    subtitle: null,
                    action: HomeAction(type: 'category', value: '$id'),
                  ),
              ],
            ),
          ],
        ),
      );
      await tester.pump();
      await tester.pump();
      if (cover == 'dialog') {
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        final dialog = showDialog<void>(
          context: tester.element(find.byType(HomePage)),
          builder: (_) => const AlertDialog(content: Text('Welcome')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(catalog.paths, isEmpty);
        navigator.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await dialog;
      }
      if (cover == 'permission') {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump(const Duration(seconds: 4));
        expect(catalog.paths, isEmpty);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      }
      await tester.pump(const Duration(milliseconds: 500));
      if (Uri.tryParse(AppConfig.apiBaseUrl)?.host != 'kidiastore.com') {
        expect(catalog.paths, isEmpty);
        await tester.pumpWidget(const SizedBox.shrink());
        return;
      }
      expect(catalog.paths, [
        '/wp-json/wc/store/v1/products',
        '/wp-json/mobishop/v1/category-page',
      ]);
      expect(catalog.lists.first['category'], '30');
      expect(catalog.lists.first['per_page'], 12);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      await tester.pump(const Duration(seconds: 8));
      const limit = 12;
      final source = StoreApiCatalogRemoteDataSource(cache);
      await source.fetchProducts(
        CatalogProductQuery(perPage: limit, categoryIds: [30]),
      );
      await source.fetchCategories(CatalogCategoryQuery());
      expect(catalog.paths, hasLength(2));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  // Use --dart-define=STORE_URL=https://kidiastore.com for the eligible case.
  // Both the revision and the catalog transports are local fakes.
  for (final stalled in [false, true]) {
    final name = stalled ? 'abandons a stalled check' : 'waits for a revision';
    testWidgets('Home shortcut $name without repeating reads', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final design = _Design();
      final catalog = _Catalog();
      final cache = PublicCatalogCache(
        catalog,
        store: _origin,
        now: tester.binding.clock.now,
      );
      final updates = StoreLiveUpdates(
        transport: catalog,
        configuredOrigin: _origin,
        currentSessionToken: () => null,
        canDeferInitialGuestRead: () async => false,
      );
      final changes = updates.changes.listen((_) => cache.invalidate());
      updates.setActive(true);
      expect(updates.isReconciling, isTrue);
      final container = ProviderContainer(
        overrides: [
          applicationIdentity58Provider.overrideWithValue(null),
          portableAppDesign58Provider.overrideWithValue(design),
          cartBadgeCountProvider.overrideWithValue(0),
          nativeStoreLiveUpdatesProvider.overrideWithValue(updates),
          catalogStoreApiClientProvider.overrideWithValue(cache),
          homeLayoutProvider.overrideWith(
            (_, locale) => HomeLayout(
              version: 1,
              page: 'home',
              locale: locale,
              updatedAt: DateTime(2026),
              catalogDesignIdentity: design,
              blocks: const [_strip],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(changes.cancel);
      addTearDown(updates.dispose);
      container.read(nativeStoreLiveUpdatesProvider);
      container.read(catalogStoreApiClientProvider);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: HomePage()),
        ),
      );
      await tester.pump();
      expect(find.text('Browse'), findsOneWidget);
      await tester.pump(Duration(milliseconds: stalled ? 3500 : 1150));
      expect(updates.isReconciling, isTrue);
      expect(catalog.lists, isEmpty);
      catalog.check.complete(
        StoreRevisionSnapshot.parse(
          {
            'version': 1,
            'type': 'mobishop_store_revisions',
            'store_origin': _origin,
            'revisions': {'catalog': 'catalog-1', 'stock': 'stock-2'},
          },
          configuredOrigin: _origin,
          authenticatedRequest: false,
        ),
      );
      await tester.pump();
      expect(updates.isReconciling, isFalse);
      await tester.pump(const Duration(milliseconds: 450));
      if (stalled ||
          Uri.tryParse(AppConfig.apiBaseUrl)?.host != 'kidiastore.com') {
        expect(catalog.lists, isEmpty);
      } else {
        expect(catalog.lists.single['category'], '87');
        await cache.get(
          '/wp-json/wc/store/v1/products',
          queryParameters: catalog.lists.single,
        );
        expect(catalog.lists, hasLength(1));
      }
      expect(catalog.checks, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      updates.dispose();
    });
  }
}
