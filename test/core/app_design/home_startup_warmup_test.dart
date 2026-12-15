import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/app/app_startup_provider.dart';
import 'package:mobishop_store_app/core/app_design/app_design_bundle58.dart';
import 'package:mobishop_store_app/core/app_design/app_design_providers58.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/core/network/public_catalog_cache.dart';
import 'package:mobishop_store_app/core/network/store_api_client.dart';
import 'package:mobishop_store_app/core/network/store_api_exception.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_design_fixture58.dart';

const _banner = '$appDesignOrigin58/banner.png';
const _cards = [
  '$appDesignOrigin58/small-1.png',
  '$appDesignOrigin58/large-2.png',
];

class _Store implements StoreApiClient {
  final requests = <Map<String, dynamic>>[];
  final images = <String>[];
  final gate = Completer<void>();
  bool fail = false;
  Completer<void>? pausedImages;

  @override
  Future<StoreApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    requests.add({'path': path, ...?queryParameters});
    await gate.future;
    if (fail) {
      throw const StoreApiException(
        kind: StoreApiFailureKind.server,
        message: 'Fixture unavailable',
      );
    }
    return StoreApiResponse(
      statusCode: 200,
      data: [
        for (var i = 1; i <= 3; i++)
          {
            'id': i,
            'name': 'Item $i',
            'is_in_stock': true,
            'images': [
              {
                'src': '$appDesignOrigin58/full-$i.png',
                'srcset': [
                  if (i != 2) '$appDesignOrigin58/small-$i.png 768w',
                  '$appDesignOrigin58/large-$i.png 1440w',
                ].join(', '),
              },
              if (i != 1) {'src': '$appDesignOrigin58/other-$i.png'},
            ],
          },
      ],
    );
  }
}

AppDesignBundle58 _design({
  int bannerCount = 1,
  bool manual = false,
  bool disabled = false,
  int category = 7,
}) {
  final data = appDesignFixture58()..['platform'] = 'woocommerce';
  final product = appDesignBlock58(data, 'saved-products');
  final home = appDesignMap58(data['home']);
  home['blocks'] = [
    for (int i = 0; i < bannerCount; i++)
      {
        'id': 'hero-$i',
        'type': 'image_banner',
        'enabled': true,
        'data': {'image_url': i == 0 ? _banner : '$_banner?slide=$i'},
      },
    {...product, 'id': 'off', 'enabled': false},
    {
      ...product,
      'enabled': !disabled,
      'catalog_query': manual
          ? {
              'kind': 'products',
              'mode': 'ids',
              'ids': [21, 42],
              'limit': 2,
            }
          : {
              'kind': 'products',
              'mode': 'category',
              'category_id': category,
              'sort': 'newest',
              'limit': 20,
            },
      'data': {
        ...appDesignMap58(product['data']),
        'limit': 'all',
        'layout': 'carousel',
        'catalog_settings': {
          'columns': 2,
          'products_per_page': 3,
          'pagination_mode': 'load_more',
        },
      },
    },
    if (!disabled) {...product, 'id': 'later'},
  ];
  return AppDesignBundle58.fromEncoded(
    appDesignRawEncoded58(data),
    platform: CommercePlatform.wooCommerce,
    storeOrigin: Uri.parse(appDesignOrigin58),
  );
}

ProviderContainer _start(_Store store, AppDesignBundle58 Function() design) {
  SharedPreferences.setMockInitialValues({});
  final container = ProviderContainer(
    overrides: [
      // Match the build store to the saved Woo design and mock transport.
      homeStoreUrlProvider.overrideWithValue(appDesignOrigin58),
      portableAppDesign58Provider.overrideWith((_) => design()),
      catalogStoreApiClientProvider.overrideWithValue(
        PublicCatalogCache(store, store: appDesignOrigin58),
      ),
      homeImageDownloadProvider.overrideWithValue((url) async {
        store.images.add(url);
        if (url.startsWith(_banner)) await store.pausedImages?.future;
      }),
    ],
  );
  container.read(appStartupProvider);
  return container;
}

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  setUp(() {
    rootBundle.evict('assets/home_artwork/manifest.json');
    rootBundle.evict('assets/home_artwork/covers.json');
    // These tests advance a virtual clock. Model a build with no matching
    // images instead of racing a real platform asset read against pump().
    messenger.setMockMessageHandler('flutter/assets', (data) async {
      final key = utf8.decode(
        data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      if (key == 'assets/home_artwork/manifest.json' ||
          key == 'assets/home_artwork/covers.json') {
        return ByteData.sublistView(Uint8List.fromList(utf8.encode('{}')));
      }
      return null;
    });
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));
  });

  testWidgets('Two covers can start with four pending static downloads', (
    tester,
  ) async {
    final store = _Store()..pausedImages = Completer<void>();
    final container = _start(store, () => _design(bannerCount: 6));
    try {
      await tester.pump();
      expect(store.images, hasLength(4));
      store.gate.complete();
      await tester.pump();
      expect(store.images, hasLength(6));
      expect(store.images, containsAll(_cards));
      expect(store.pausedImages!.isCompleted, isFalse);
      store.pausedImages!.complete();
      await tester.pump(const Duration(milliseconds: 1250));
      expect(store.images.toSet(), hasLength(8));
      expect(store.images, hasLength(8));
    } finally {
      container.dispose();
    }
  });

  for (final pending in [true, false]) {
    testWidgets(
      'Home reuses the ${pending ? 'pending' : 'completed'} first page without delaying startup',
      (tester) async {
        final store = _Store();
        final container = _start(store, () => _design());
        try {
          await tester.pump();
          expect(container.read(appStartupProvider).isLoading, isTrue);
          expect(store.requests, hasLength(1));
          final request = store.requests.single;
          expect(request['path'], '/wp-json/wc/store/v1/products');
          expect(request['_fields'], contains('images'));
          expect(request['page'], 1);
          expect(request['per_page'], 3);
          expect(request['category'], '7');
          if (!pending) store.gate.complete();
          await tester.pump(const Duration(milliseconds: 1250));
          expect(container.read(appStartupProvider).hasValue, isTrue);
          expect(
            store.images,
            unorderedEquals([_banner, if (!pending) ..._cards]),
          );

          final viewport = container.read(homeCatalogViewportProvider('en'));
          expect(viewport.contains('saved-products'), isTrue);
          expect(viewport.contains('later'), isFalse);
          expect(viewport.request('saved-products'), isFalse);
          expect(
            container
                .read(homeCatalogViewportProvider('ar'))
                .contains('saved-products'),
            isFalse,
            reason: 'Only the first viewport inherits the launch demand',
          );
          final layout = homeLayoutProvider('en');
          container.listen(layout, (_, _) {});
          await tester.pump();
          if (pending) {
            expect(container.read(layout).isLoading, isTrue);
            store.gate.complete();
            await tester.pump();
          }
          final blocks = container
              .read(layout)
              .requireValue
              .resolvedCatalogBlocks;
          final grid = blocks['saved-products']! as ProductGridBlock;
          expect(grid.items, hasLength(3));
          expect(blocks.keys, isNot(contains('later')));
          expect(store.requests, hasLength(1));
          expect(store.images, unorderedEquals([_banner, ..._cards]));
        } finally {
          container.dispose();
        }
      },
    );
  }

  testWidgets(
    'A replaced design never warms stale product pictures or replays splash',
    (tester) async {
      final store = _Store();
      var design = _design();
      final container = _start(store, () => design);
      try {
        final startup = container.read(appStartupProvider.future);
        await tester.pump();
        expect(store.requests, hasLength(1));
        design = _design(category: 18);
        container.invalidate(portableAppDesign58Provider);
        await tester.pump();
        store.gate.complete();
        await tester.pump(const Duration(milliseconds: 1250));
        expect(container.read(appStartupProvider.future), same(startup));
        expect(container.read(appStartupProvider).hasValue, isTrue);
        expect(store.images.where((url) => url != _banner), isEmpty);
      } finally {
        container.dispose();
      }
    },
  );

  for (final manual in [true, false]) {
    testWidgets(
      'Startup skips ${manual ? 'manual selections and later rows' : 'disabled products'}',
      (tester) async {
        final store = _Store();
        final container = _start(
          store,
          () => _design(manual: manual, disabled: !manual),
        );
        try {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 1250));
          expect(container.read(appStartupProvider).hasValue, isTrue);
          expect(store.requests, isEmpty);
        } finally {
          container.dispose();
        }
      },
    );
  }

  testWidgets(
    'A failed product warmup leaves startup and normal Home reads usable',
    (tester) async {
      final store = _Store()..fail = true;
      final container = _start(store, () => _design());
      try {
        store.gate.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1250));
        expect(container.read(appStartupProvider).hasValue, isTrue);
        expect(store.requests, hasLength(1));
        store.fail = false;
        container
            .read(homeCatalogViewportProvider('en'))
            .request('saved-products');
        final layout = homeLayoutProvider('en');
        container.listen(layout, (_, _) {});
        await tester.pump();
        expect(
          container.read(layout).requireValue.resolvedCatalogBlocks.keys,
          contains('saved-products'),
        );
        expect(store.requests, hasLength(2));
      } finally {
        container.dispose();
      }
    },
  );
}
