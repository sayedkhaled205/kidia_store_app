import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_grid.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_recommendations.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/shared/widgets/product/catalog_photo_viewport.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_image_swiper.dart';
import 'package:mobishop_store_app/shared/widgets/product/shared_product_card_provider.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card_data.dart';

import '../../product/support/product_test_data.dart';
import '../../wishlist/support/wishlist_test_data.dart'
    show FakeWishlistCatalogRepository, catalogPage;

class _Images implements BaseCacheManager {
  final requests = <String>[];

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool? withProgress = false,
  }) async* {
    requests.add(url);
    yield await Completer<FileInfo>().future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

String _url(int id) => 'https://images.invalid/$id.jpg';

final _items = [
  for (var id = 1; id <= 12; id++)
    CatalogProduct(
      id: id,
      name: 'Item $id',
      slug: 'item-$id',
      type: 'simple',
      prices: testMoney,
      images: [CatalogImage(source: Uri.parse(_url(id)))],
    ),
];

const _settings = CmsPageComponent(
  id: 'product_grid',
  type: 'product_grid',
  enabled: true,
  settings: {'columns': 2, 'limit': 12, 'image_ratio': 1, 'show_name': false},
);

Widget _photo(int id) => SizedBox(
  height: 140,
  child: ProductImageSwiper(
    enabled: true,
    imageUrls: [_url(id), _url(-id)],
    semanticLabel: 'Item $id',
  ),
);

void main() {
  late _Images cache;
  late ScrollController scroll;
  setUp(() {
    scroll = ScrollController();
    cache = _Images();
    CachedNetworkImageProvider.defaultCacheManager = cache;
    addTearDown(() {
      scroll.dispose();
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    });
  });

  testWidgets(
    'a resized viewport unlocks newly visible covers without a scroll',
    (tester) async {
      final height = ValueNotifier<double>(100);
      addTearDown(height.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<double>(
              valueListenable: height,
              builder: (_, size, child) => SizedBox(height: size, child: child),
              child: SingleChildScrollView(
                controller: scroll,
                child: Column(
                  children: [
                    const SizedBox(height: 150),
                    Builder(
                      builder: (context) => CatalogPhotoViewport.belowFirstRow(
                        context,
                        _photo(1),
                      ),
                    ),
                    Builder(
                      builder: (context) => CatalogPhotoViewport.belowFirstRow(
                        context,
                        _photo(2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(cache.requests, isEmpty);
      height.value = 180;
      await tester.pumpAndSettle();
      expect(cache.requests, [_url(1)]);
      expect(scroll.offset, 0);
      height.value = 400;
      await tester.pumpAndSettle();
      expect(cache.requests, [_url(1), _url(2)]);
    },
  );

  for (final shared in [true, false]) {
    testWidgets(
      'product recommendations load two rows and skip distant covers, shared $shared',
      (tester) async {
        final repo = FakeWishlistCatalogRepository(
          onGetProducts: (_) async => catalogPage(_items),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedProductCardProvider.overrideWithValue(
                shared ? _settings : null,
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: SizedBox(
                  width: 320,
                  height: 300,
                  child: SingleChildScrollView(
                    controller: scroll,
                    child: Column(
                      children: [
                        const SizedBox(height: 800),
                        CatalogRecommendations(
                          repository: repo,
                          relatedTo: simpleProduct,
                          settings: _settings,
                          horizontalPadding: 0,
                          cardBuilder: (item, _) => _photo(item.id),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final priority = [for (var i = 1; i <= 4; i++) _url(i)];
        expect(cache.requests, unorderedEquals(priority));
        scroll.jumpTo(1);
        await tester.pumpAndSettle();
        expect(cache.requests, unorderedEquals(priority));

        // Jump past row three. It should load only when we return to it.
        scroll.jumpTo(scroll.position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(cache.requests, containsAll([_url(11), _url(12)]));
        expect(cache.requests, isNot(contains(_url(5))));
        scroll.jumpTo(1120);
        await tester.pumpAndSettle();
        expect(cache.requests, containsAll([_url(5), _url(6)]));
        expect(cache.requests.toSet(), hasLength(cache.requests.length));
        expect(repo.productQueries, hasLength(1));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('recommendations use the outer viewport, shared $shared', (
      tester,
    ) async {
      final repo = FakeWishlistCatalogRepository(
        onGetProducts: (_) async => catalogPage(_items),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedProductCardProvider.overrideWithValue(
              shared ? _settings : null,
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 320,
                height: 300,
                child: SingleChildScrollView(
                  controller: scroll,
                  child: CatalogRecommendations(
                    repository: repo,
                    settings: _settings,
                    horizontalPadding: 0,
                    cardBuilder: (item, fit) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [_photo(item.id), Text('Price ${item.id}')],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Price '), findsNWidgets(12));
      expect(cache.requests, [for (var i = 1; i <= 4; i++) _url(i)]);
      final first = find.byType(ProductImageSwiper).first;
      await tester.drag(first, const Offset(-140, 0));
      await tester.pumpAndSettle();
      expect(cache.requests.last, _url(-1));
      expect(cache.requests, hasLength(5));
      scroll.jumpTo(1);
      await tester.pumpAndSettle();
      expect(
        cache.requests,
        unorderedEquals([_url(-1), for (final p in _items) _url(p.id)]),
      );
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(cache.requests, hasLength(13));
      expect(repo.productQueries, hasLength(1));
    });
  }

  testWidgets('catalog keeps the full mounted rows and restores lookahead', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            height: 140,
            child: CustomScrollView(
              controller: scroll,
              scrollCacheExtent: const ScrollCacheExtent.pixels(1500),
              slivers: [
                CatalogProductGrid(
                  items: _items.map(StoreProductCardData.catalog).toList(),
                  settings: _settings,
                  onTap: (_) => () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byType(ProductImageSwiper, skipOffstage: false),
      findsNWidgets(12),
    );
    expect(cache.requests, [_url(1), _url(2)]);
    scroll.jumpTo(1);
    await tester.pumpAndSettle();
    expect(cache.requests, unorderedEquals(_items.map((p) => _url(p.id))));
  });

  for (final scenario in [
    (height: 0.0, offset: 0.0, platform: TargetPlatform.android),
    (height: 100.0, offset: 1.0, platform: TargetPlatform.android),
    (height: 100.0, offset: 0.0, platform: TargetPlatform.iOS),
  ]) {
    testWidgets('no deferral for $scenario', (tester) async {
      final controller = ScrollController(initialScrollOffset: scenario.offset);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: scenario.height,
              child: SingleChildScrollView(
                controller: controller,
                child: Column(
                  children: [
                    const SizedBox(height: 160),
                    Builder(
                      builder: (context) => CatalogPhotoViewport.belowFirstRow(
                        context,
                        _photo(1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(cache.requests, [_url(1)]);
    }, variant: TargetPlatformVariant.only(scenario.platform));
  }

  testWidgets('no vertical scrollable or unrelated grid stays eager', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            Builder(
              builder: (context) =>
                  CatalogPhotoViewport.belowFirstRow(context, _photo(1)),
            ),
            SizedBox(
              height: 100,
              child: SingleChildScrollView(
                child: Column(
                  children: [const SizedBox(height: 120), _photo(2)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    expect(cache.requests, [_url(1), _url(2)]);
  });
}
