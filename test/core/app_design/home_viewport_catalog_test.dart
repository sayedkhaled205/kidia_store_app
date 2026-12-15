import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_design_bundle58.dart';
import 'package:mobishop_store_app/core/app_design/app_design_providers58.dart';
import 'package:mobishop_store_app/core/app_design/application_identity_provider58.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/core/network/public_catalog_cache.dart';
import 'package:mobishop_store_app/core/network/store_api_client.dart';
import 'package:mobishop_store_app/core/network/store_api_exception.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/catalog/data/datasources/catalog_remote_data_source.dart';
import 'package:mobishop_store_app/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/home/presentation/pages/home_page.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_design_fixture58.dart';

class _CountingStore implements StoreApiClient {
  final reads = <int>[];
  final fail = <int>{};
  final hold = <int, Completer<void>>{};

  @override
  Future<StoreApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    expect(path, '/wp-json/wc/store/v1/products');
    expect(queryParameters!['_fields'], contains('images'));
    final category = int.parse('${queryParameters['category']}');
    reads.add(category);
    await hold[category]?.future;
    if (fail.contains(category)) {
      throw const StoreApiException(
        kind: StoreApiFailureKind.server,
        message: 'Temporary fixture failure',
      );
    }
    return StoreApiResponse(
      statusCode: 200,
      data: [
        {'id': category, 'name': 'Catalog item $category', 'is_in_stock': true},
      ],
    );
  }
}

AppDesignBundle58 _design({
  bool startBelowFold = false,
  int categoryOffset = 0,
}) {
  final data = appDesignFixture58()..['platform'] = 'woocommerce';
  final home = appDesignMap58(data['home']);
  final blocks = home['blocks'] as List;
  final product = appDesignMap58(blocks[1]);
  Map<String, Object> gap(int id) => {
    'id': 'gap-$id',
    'type': 'spacer',
    'enabled': true,
    'data': {'height': 420},
  };
  home['blocks'] = [
    blocks.first,
    if (startBelowFold) ...[gap(-2), gap(-1)],
    for (var index = 1; index <= 7; index++) ...[
      {
        ...product,
        'id': 'products-$index',
        'catalog_query': {
          'kind': 'products',
          'mode': 'category',
          'category_id': categoryOffset + index,
          'limit': 8,
          'sort': 'name',
        },
      },
      gap(index),
    ],
  ];
  return AppDesignBundle58.fromEncoded(
    appDesignRawEncoded58(data),
    platform: CommercePlatform.wooCommerce,
    storeOrigin: Uri.parse(appDesignOrigin58),
  );
}

Future<ProviderContainer> _showHome(
  WidgetTester tester,
  _CountingStore network, {
  bool startBelowFold = false,
  AppDesignBundle58 Function()? readDesign,
  DateTime Function()? cacheClock,
  bool cacheReads = true,
  bool settle = true,
  ValueNotifier<bool>? tabActive,
}) async {
  tester.view.physicalSize = const Size(390, 580);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({});
  final repository = CatalogRepositoryImpl(
    StoreApiCatalogRemoteDataSource(
      cacheReads
          ? PublicCatalogCache(
              network,
              store: 'https://fixture.example.invalid',
              now: cacheClock,
            )
          : network,
    ),
  );
  final design = _design(startBelowFold: startBelowFold);
  final container = ProviderContainer(
    overrides: [
      applicationIdentity58Provider.overrideWithValue(null),
      portableAppDesign58Provider.overrideWith(
        (_) => readDesign?.call() ?? design,
      ),
      cartBadgeCountProvider.overrideWithValue(0),
      catalogRepositoryProvider.overrideWithValue(repository),
      homeImageDownloadProvider.overrideWithValue((_) async {}),
      cmsPageLayoutProvider.overrideWith(
        (ref, page) async => CmsPageLayout.fallback(page),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: const [Locale('en')],
        home: tabActive == null
            ? const HomePage()
            : ValueListenableBuilder<bool>(
                valueListenable: tabActive,
                builder: (_, visible, child) =>
                    TickerMode(enabled: visible, child: child!),
                child: const HomePage(),
              ),
      ),
    ),
  );
  if (settle) await _frames(tester);
  return container;
}

Future<void> _frames(WidgetTester tester) async {
  for (var frame = 0; frame < 8; frame++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

ScrollController _homeScroll(WidgetTester tester) =>
    tester.widget<CustomScrollView>(find.byType(CustomScrollView)).controller!;

Future<void> _closeHome(
  WidgetTester tester,
  ProviderContainer container,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  container.dispose();
  await tester.pump();
}

void main() {
  testWidgets('The first visible product row starts in its layout frame', (
    tester,
  ) async {
    final network = _CountingStore()..hold[1] = Completer<void>();
    final container = await _showHome(tester, network, settle: false);
    expect(network.reads, isEmpty, reason: 'Wait for viewport measurement');
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('Saved heading'), findsOneWidget);
    expect(network.reads, [1]);
    network.hold.remove(1)!.complete();
    await _frames(tester);
    expect(find.text('Catalog item 1'), findsOneWidget);
    expect(network.reads, [1]);
    await _closeHome(tester, container);
  });

  testWidgets('Visible rows start together even if the first read is slow', (
    tester,
  ) async {
    final network = _CountingStore()..hold[1] = Completer<void>();
    final container = await _showHome(
      tester,
      network,
      cacheReads: false,
      settle: false,
    );
    tester.view.physicalSize = const Size(390, 1300);
    await tester.pump(const Duration(milliseconds: 16));
    expect(network.reads, [1, 2]);
    network.hold.remove(1)!.complete();
    await _frames(tester);
    expect(find.text('Catalog item 1'), findsOneWidget);
    expect(find.text('Catalog item 2'), findsOneWidget);
    expect(network.reads, [1, 2]);
    await _closeHome(tester, container);
  });

  testWidgets('retained tab catches up once when a hidden cold read ends', (
    tester,
  ) async {
    final active = ValueNotifier(true);
    addTearDown(active.dispose);
    final network = _CountingStore()..hold[1] = Completer<void>();
    final container = await _showHome(
      tester,
      network,
      cacheReads: false,
      tabActive: active,
    );
    expect(network.reads, [1]);
    active.value = false;
    await _frames(tester);
    final viewport = container.read(homeCatalogViewportProvider('en'));
    for (var i = 0; i < 5; i++) {
      expect(viewport.deferIfHidden(), isTrue);
    }
    active.value = true;
    await _frames(tester);
    expect(network.reads, [1], reason: 'Keep the cold request in flight');
    network.hold.remove(1)!.complete();
    await _frames(tester);
    expect(network.reads, [1, 1], reason: 'Replay only one stock change');
    expect(viewport.needsRefresh, isFalse);
    expect(find.text('Catalog item 1'), findsOneWidget);
    await _closeHome(tester, container);
  });

  testWidgets('Home polling waits for the shopper to come back', (
    tester,
  ) async {
    final network = _CountingStore();
    final container = await _showHome(tester, network, cacheReads: false);
    final navigator = Navigator.of(tester.element(find.byType(HomePage)));
    unawaited(
      navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Product detail')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 2));
    await _frames(tester);
    expect(network.reads, [1], reason: 'No hidden Home catalog read');
    navigator.pop();
    await tester.pumpAndSettle();
    await _frames(tester);
    expect(network.reads, [1, 1], reason: 'Exactly one catch-up on Back');
    await tester.pump(const Duration(minutes: 1));
    await _frames(tester);
    expect(network.reads, [1, 1, 1], reason: 'Visible polling continues');
    await _closeHome(tester, container);
  });

  testWidgets(
    'Woo Home starts only visible reads, then follows forward scroll',
    (tester) async {
      final network = _CountingStore();
      var clock = DateTime(2026);
      final container = await _showHome(
        tester,
        network,
        cacheClock: () => clock,
      );
      expect(find.text('Saved heading'), findsOneWidget);
      expect(find.text('Catalog item 1'), findsOneWidget);
      expect(network.reads, [1]);
      await tester.pump(const Duration(seconds: 8));
      expect(network.reads, [1]);
      // A scroll-only load does not revalidate resolved rows, even if their
      // entries have reached the normal network revalidation interval.
      clock = clock.add(const Duration(minutes: 2));

      final scroll = _homeScroll(tester);
      for (var step = 0; step < 60 && network.reads.length < 7; step++) {
        scroll.jumpTo(
          (scroll.offset + 140).clamp(0, scroll.position.maxScrollExtent),
        );
        await _frames(tester);
        if (step == 4) {
          expect(network.reads.length, inInclusiveRange(2, 3));
        }
      }
      expect(network.reads, [1, 2, 3, 4, 5, 6, 7]);
      scroll.jumpTo(0);
      await _frames(tester);
      expect(find.text('Catalog item 1'), findsOneWidget);
      expect(network.reads, [1, 2, 3, 4, 5, 6, 7]);
      await _closeHome(tester, container);
    },
  );

  testWidgets('Woo Home keeps below-fold sections idle until scroll', (
    tester,
  ) async {
    final network = _CountingStore();
    final container = await _showHome(tester, network, startBelowFold: true);
    expect(find.text('Saved heading'), findsOneWidget);
    expect(network.reads, isEmpty);

    final scroll = _homeScroll(tester);
    scroll.jumpTo(590);
    await _frames(tester);
    expect(network.reads, [1]);
    await _closeHome(tester, container);
  });

  testWidgets('A newly visible failure can be retried within Home', (
    tester,
  ) async {
    final network = _CountingStore()..fail.add(1);
    final container = await _showHome(tester, network);
    expect(network.reads, [1]);
    final retry = find.text('Reload this section');
    expect(retry, findsOneWidget);
    network.fail.clear();
    await tester.tap(retry);
    await _frames(tester);
    expect(network.reads, [1, 1]);
    expect(find.text('Catalog item 1'), findsOneWidget);
    expect(retry, findsNothing);
    await _closeHome(tester, container);
  });

  testWidgets('A late response from a replaced design cannot paint Home', (
    tester,
  ) async {
    final oldRequest = Completer<void>();
    final network = _CountingStore()..hold[1] = oldRequest;
    var design = _design();
    final container = await _showHome(
      tester,
      network,
      readDesign: () => design,
      cacheReads: false,
    );
    expect(network.reads, [1]);

    design = _design(categoryOffset: 100);
    container.invalidate(portableAppDesign58Provider);
    await _frames(tester);
    expect(network.reads, [1, 101]);
    expect(find.text('Catalog item 101'), findsOneWidget);

    oldRequest.complete();
    await _frames(tester);
    expect(find.text('Catalog item 101'), findsOneWidget);
    expect(find.text('Catalog item 1'), findsNothing);
    expect(network.reads, [1, 101]);
    await _closeHome(tester, container);
  });

  testWidgets('A reused block ID cannot display a previous source', (
    tester,
  ) async {
    final network = _CountingStore();
    var design = _design();
    final container = await _showHome(
      tester,
      network,
      readDesign: () => design,
    );
    expect(find.text('Catalog item 1'), findsOneWidget);

    final newRequest = Completer<void>();
    network.hold[101] = newRequest;
    design = _design(categoryOffset: 100);
    container.invalidate(portableAppDesign58Provider);
    await _frames(tester);
    expect(find.text('Catalog item 1'), findsNothing);
    expect(network.reads, [1, 101]);

    newRequest.complete();
    await _frames(tester);
    expect(find.text('Catalog item 101'), findsOneWidget);
    await _closeHome(tester, container);
  });

  testWidgets(
    'A newly visible row paints while a slow first row is still pending',
    (tester) async {
      final firstRequest = Completer<void>();
      final network = _CountingStore()..hold[1] = firstRequest;
      final container = await _showHome(tester, network, cacheReads: false);
      expect(network.reads, [1]);

      _homeScroll(tester).jumpTo(650);
      await _frames(tester);
      expect(network.reads, [1, 2]);
      expect(find.text('Catalog item 2'), findsOneWidget);
      expect(find.text('Catalog item 1'), findsNothing);

      firstRequest.complete();
      await _frames(tester);
      expect(network.reads, [1, 2]);
      await _closeHome(tester, container);
    },
  );
}
