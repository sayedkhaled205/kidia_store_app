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
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_layout.dart';
import 'package:mobishop_store_app/features/home/presentation/pages/home_page.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _origin = 'https://kidiastore.com';

class _Design extends Fake implements AppDesignBundle58 {
  @override
  CommercePlatform get platform => CommercePlatform.wooCommerce;
  @override
  Uri get storeOrigin => Uri.parse(_origin);
  @override
  CmsPageLayout pageLayout(String page) => CmsPageLayout.fallback(page);
}

class _Catalog implements StoreApiClient, StoreChangeTransport {
  final check = Completer<StoreRevisionSnapshot>();
  int checks = 0;
  final lists = <Map<String, dynamic>>[];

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
