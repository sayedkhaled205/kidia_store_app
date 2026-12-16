import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobishop_store_app/core/network/public_catalog_cache.dart';
import 'package:mobishop_store_app/core/network/store_api_client.dart';
import 'package:mobishop_store_app/core/network/store_api_exception.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';

class Reader implements StoreApiClient {
  int calls = 0;
  Future<StoreApiResponse> Function() read = () async => const StoreApiResponse(
    data: [
      {'id': 7},
    ],
    statusCode: 200,
  );
  @override
  Future<StoreApiResponse> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) {
    calls++;
    return read();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const path = '/wp-json/wc/store/v1/products';
  const offline = StoreApiException(
    kind: StoreApiFailureKind.connection,
    message: 'offline',
  );
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const deals = <String, dynamic>{
    'page': 1,
    'per_page': 20,
    'on_sale': true,
    'orderby': 'date',
    'order': 'desc',
  };
  const popular = <String, dynamic>{
    'page': 1,
    'per_page': 12,
    'orderby': 'popularity',
    'order': 'desc',
  };

  const shortcut = {
    'page': 1,
    'per_page': 12,
    'category': '30',
    'orderby': 'date',
    'order': 'desc',
  };
  const rail = '/wp-json/mobishop/v1/category-page';
  const firstPage = {'page': 1, 'per_page': 100, '_mobile_cache_bust': 33};

  final related = CatalogProductQuery(
    categoryIds: [41, 55],
    excludeIds: [13],
    sort: CatalogSort.popularity,
    perPage: 12,
  ).toStoreApiQuery();
  test(
    'related uses one free slot, exposes four rows and joins exact read',
    () async {
      final reader = Reader()
        ..read = () async =>
            const StoreApiResponse(data: [1, 2, 3, 4, 5], statusCode: 200);
      final cache = PublicCatalogCache(reader, store: 'store');
      final seen = <dynamic>[];
      await cache.prepareList(popular);
      await cache.prepareList(deals);
      await cache.prepareRelated(related, onRows: seen.addAll);
      expect(reader.calls, 2);
      expect(seen, isEmpty);
      cache.discardPreparedLists();
      await Future.wait([
        cache.prepareRelated(related, onRows: seen.addAll),
        cache.prepareRelated({
          ...related,
          'exclude': '12',
        }, onRows: seen.addAll),
      ]);
      expect(reader.calls, 3);
      expect(seen, [1, 2, 3, 4]);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      final response = await cache.get(path, queryParameters: related);
      expect(response.data, [1, 2, 3, 4, 5]);
      await cache.prepareRelated({
        ...related,
        'exclude': '99',
      }, onRows: seen.addAll);
      expect(reader.calls, 3);
    },
  );

  test(
    'related refuses filters, fallback, invalid IDs and non-first pages',
    () async {
      final reader = Reader();
      final cache = PublicCatalogCache(reader, store: 'store');
      for (final invalid in [
        {...related}..remove('category'),
        {...related, 'category': '0,31'},
        {...related, 'category': '41,41'},
        {...related, 'exclude': '13,12'},
        {...related, 'exclude': 13},
        {...related, 'orderby': 'date'},
        {...related, 'order': 'asc'},
        {...related, 'page': 2},
        {...related, 'per_page': 13},
        {...related, 'search': 'coats'},
      ]) {
        await cache.prepareRelated(invalid, onRows: (_) {});
      }
      expect(reader.calls, 0);
    },
  );

  for (final cause in ['publish', 'elapsed', 'pause']) {
    test('related discards pending media and rows after $cause', () async {
      var now = DateTime(2026);
      final held = Completer<StoreApiResponse>();
      final reader = Reader()..read = () => held.future;
      final cache = PublicCatalogCache(reader, store: 'store', now: () => now);
      final seen = <dynamic>[];
      final task = cache.prepareRelated(related, onRows: seen.addAll);
      await Future<void>.delayed(Duration.zero);
      expect(reader.calls, 1);
      if (cause == 'publish') cache.invalidate();
      if (cause == 'pause') cache.discardPreparedLists();
      if (cause == 'elapsed') now = now.add(const Duration(seconds: 12));
      held.complete(const StoreApiResponse(data: [1], statusCode: 200));
      await task;
      expect(seen, isEmpty);
      await cache.get(path, queryParameters: related);
      expect(reader.calls, 2);
    });
  }

  test(
    'rail is optional, single-use, and leaves both card slots free',
    () async {
      final reader = Reader();
      final cache = PublicCatalogCache(reader, store: 'store');
      final held = Completer<StoreApiResponse>();
      final original = reader.read;
      reader.read = () => reader.calls == 2 ? held.future : original();
      final seen = <dynamic>[];
      await cache.prepareList(
        shortcut,
        fromPromotion: true,
        withCategoryRail: true,
        onRows: seen.addAll,
      );
      expect(seen, isNotEmpty);
      expect(reader.calls, 2);
      const banner = {'page': 1, 'per_page': 12, 'search': 'summer'};
      await cache.prepareList(
        banner,
        fromPromotion: true,
        withCategoryRail: true,
      );
      expect(reader.calls, 3);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      final join = cache.get(rail, queryParameters: firstPage);
      await cache.get(path, queryParameters: shortcut);
      await cache.get(path, queryParameters: banner);
      expect(reader.calls, 3);
      held.complete(const StoreApiResponse(statusCode: 200, data: [17]));
      expect((await join).data, [17]);
      await cache.get(rail, queryParameters: {...firstPage, 'page': 2});
      expect(reader.calls, 4);
    },
  );

  for (final cause in ['publish', 'pause', 'elapsed', 'failure', 'search']) {
    test(
      'rail requires a fresh public category shortcut after $cause',
      () async {
        var now = DateTime(2026);
        final reader = Reader();
        final cache = PublicCatalogCache(
          reader,
          store: 'store',
          now: () => now,
        );
        final original = reader.read;
        if (cause == 'failure') reader.read = () async => throw offline;
        await cache.prepareList(
          cause == 'search'
              ? {'page': 1, 'per_page': 12, 'search': 'sale'}
              : shortcut,
          fromPromotion: true,
          withCategoryRail: true,
        );
        await Future<void>.delayed(Duration.zero);
        expect(reader.calls, cause == 'search' ? 1 : 2);
        reader.read = original;
        if (cause == 'publish') cache.invalidate();
        if (cause == 'pause') cache.discardPreparedLists();
        if (cause == 'elapsed') now = now.add(const Duration(seconds: 12));
        final before = reader.calls;
        await cache.get(rail, queryParameters: firstPage);
        expect(reader.calls, before + 1);
      },
    );
  }

  test('only a live and unused promotion can warm its leading pair', () async {
    final reader = Reader();
    final cache = PublicCatalogCache(reader, store: 'store');
    const promo = {'page': 1, 'per_page': 12, 'search': 'coats'};
    final seen = <int>[];
    void onRows(List<dynamic> rows) => seen.addAll(rows.cast<int>());
    final held = Completer<StoreApiResponse>();
    reader.read = () => held.future;
    final pending = cache.prepareList(
      promo,
      fromPromotion: true,
      onRows: onRows,
    );
    await Future<void>.delayed(Duration.zero);
    cache.invalidate();
    held.complete(const StoreApiResponse(data: [1, 2, 3], statusCode: 200));
    await pending;
    expect(seen, isEmpty);
    await cache.prepareList(promo, fromPromotion: true, onRows: onRows);
    expect(seen, [1, 2]);
    expect((await cache.get(path, queryParameters: promo)).data, [1, 2, 3]);
    await cache.prepareList(deals, onRows: onRows);
    expect(seen, [1, 2]);
  });
  test(
    'the configured discount page can reuse the exact 12-row request',
    () async {
      final reader = Reader();
      final cache = PublicCatalogCache(reader, store: 'store');
      final twelve = {...deals, 'per_page': 12};
      await cache.prepareList(twelve);
      expect(reader.calls, 1);
      await cache.get(path, queryParameters: twelve);
      expect(reader.calls, 1);
      await cache.get(path, queryParameters: deals);
      expect(reader.calls, 2);
    },
  );
  test('only approved public navigation shapes can be prepared', () async {
    final reader = Reader();
    final cache = PublicCatalogCache(reader, store: 'store');
    const promo = {'page': 1, 'per_page': 12, 'search': 'summer'};
    const category = {
      'page': 1,
      'per_page': 12,
      'category': '72',
      'orderby': 'date',
      'order': 'desc',
    };
    await cache.prepareList(promo);
    await cache.prepareList(category);
    await cache.prepareList({...promo, 'per_page': 90}, fromPromotion: true);
    await cache.prepareList({...promo, 'email': 'foo'}, fromPromotion: true);
    await cache.prepareList({
      ...category,
      'category': '1,2',
    }, fromPromotion: true);
    await cache.prepareList({...category, 'page': 2}, fromPromotion: true);
    expect(reader.calls, 0);
    await cache.prepareList(promo, fromPromotion: true);
    await cache.prepareList(category, fromPromotion: true);
    expect(reader.calls, 2);
    await cache.get(path, queryParameters: category);
    expect(reader.calls, 2);
    cache.discardPreparedLists();
    await cache.get(path, queryParameters: promo);
    expect(reader.calls, 3);
  });
  test(
    'a prepared public list stays off disk and joins one matching read',
    () async {
      final reader = Reader();
      final cache = PublicCatalogCache(reader, store: 'store');
      final held = Completer<StoreApiResponse>();
      reader.read = () => held.future;
      final prepare = cache.prepareList(deals);
      await cache.prepareList(deals);
      expect(reader.calls, 1);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      final read = cache.get(path, queryParameters: deals);
      await Future<void>.delayed(Duration.zero);
      expect(reader.calls, 1);
      held.complete(
        const StoreApiResponse(
          data: [
            {'id': 17},
          ],
          statusCode: 200,
        ),
      );
      await prepare;
      expect((await read).fromSnapshot, false);
      await cache.prepareList(deals);
      expect(reader.calls, 1);
    },
  );
  test(
    'preparation ignores searches, extra fields, other pages and other queries',
    () async {
      final reader = Reader();
      final cache = PublicCatalogCache(reader, store: 'store');
      await cache.prepareList({...popular, 'search': 'hat'});
      await cache.prepareList({...popular, 'customer': 1});
      await cache.prepareList({...popular, 'page': 2});
      expect(reader.calls, 0);
      await cache.prepareList(popular);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      await cache.get(path, queryParameters: deals);
      expect(reader.calls, 2);
      await cache.get(path, queryParameters: popular);
      expect(reader.calls, 2);
    },
  );
  for (final cause in ['publish', 'pause', 'elapsed', 'failure']) {
    test('fresh read replaces prepared response after $cause', () async {
      var now = DateTime(2026);
      final reader = Reader();
      final cache = PublicCatalogCache(reader, store: 'store', now: () => now);
      final original = reader.read;
      if (cause == 'failure') reader.read = () async => throw offline;
      await cache.prepareList(deals);
      reader.read = original;
      if (cause == 'publish') cache.invalidate();
      if (cause == 'pause') cache.discardPreparedLists();
      if (cause == 'elapsed') now = now.add(const Duration(seconds: 12));
      await cache.get(path, queryParameters: deals);
      expect(reader.calls, 2);
    });
  }
  test(
    'tag retries share a pending read but never cache settled results',
    () async {
      const tags = '/wp-json/wc/store/v1/products/tags';
      final reader = Reader();
      final cache = PublicCatalogCache(reader, store: 'store');
      final held = Completer<StoreApiResponse>();
      reader.read = () => held.future;
      final first = cache.get(
        tags,
        queryParameters: {'page': 1, 'search': 'a'},
      );
      await expectLater(
        first.timeout(const Duration(milliseconds: 1)),
        throwsA(isA<TimeoutException>()),
      );
      final retry = cache.get(
        tags,
        queryParameters: {'search': 'a', 'page': 1},
      );
      expect(reader.calls, 1);
      held.complete(const StoreApiResponse(data: []));
      await Future.wait([first, retry]);
      reader.read = () => SynchronousFuture(const StoreApiResponse(data: []));
      await cache.get(tags, queryParameters: {'page': 1, 'search': 'a'});
      await cache.get(tags, queryParameters: {'page': 1, 'search': 'a'});
      expect(reader.calls, 3);
    },
  );

  test(
    'tag errors release pending reads and invalidation keeps new requests',
    () async {
      const tags = '/wp-json/wc/store/v1/products/tags';
      final reader = Reader();
      final cache = PublicCatalogCache(reader, store: 'store');
      var held = Completer<StoreApiResponse>();
      reader.read = () => held.future;
      final first = cache.get(tags);
      final firstFailure = expectLater(first, throwsA(same(offline)));
      cache.invalidate();
      final old = held;
      held = Completer<StoreApiResponse>();
      final second = cache.get(tags);
      final shared = cache.get(tags);
      expect(reader.calls, 1);
      old.completeError(offline);
      await firstFailure;
      await Future<void>.delayed(Duration.zero);
      expect(reader.calls, 2);
      held.complete(const StoreApiResponse(data: []));
      await Future.wait([second, shared]);
      await cache.get(tags);
      expect(reader.calls, 3);
    },
  );

  test(
    'repeated invalidations queue one latest read behind each in-flight read',
    () async {
      final reader = Reader();
      final reads = List.generate(3, (_) => Completer<StoreApiResponse>());
      reader.read = () => reads[reader.calls - 1].future;
      final cache = PublicCatalogCache(reader, store: 'store');
      final original = cache.get(path);
      await Future<void>.delayed(Duration.zero);
      expect(reader.calls, 1);

      cache.invalidate();
      final followUp = cache.get(path);
      await Future<void>.delayed(Duration.zero);
      expect(reader.calls, 1);
      cache.invalidate();
      final shared = cache.get(path);
      await Future<void>.delayed(Duration.zero);
      expect(reader.calls, 1);

      const originalResponse = StoreApiResponse(
        data: [
          {'id': 7},
        ],
      );
      reads[0].complete(originalResponse);
      expect(await original, same(originalResponse));
      await Future<void>.delayed(Duration.zero);
      expect(reader.calls, 2);

      // This caller belongs to the generation that actually started after both
      // invalidations, so it shares the active read, not an extra follow-up.
      final current = cache.get(path);
      await Future<void>.delayed(Duration.zero);
      cache.invalidate();
      final newest = cache.get(path);
      final newestShared = cache.get(path);
      await Future<void>.delayed(Duration.zero);
      expect(reader.calls, 2);

      const followUpResponse = StoreApiResponse(
        data: [
          {'id': 8},
        ],
      );
      reads[1].complete(followUpResponse);
      expect(
        await Future.wait([followUp, shared, current]),
        everyElement(same(followUpResponse)),
      );
      expect(reader.calls, 3);
      final preferences = await SharedPreferences.getInstance();
      final key = PublicCatalogCache.snapshotPreferenceKey('store');
      expect(preferences.containsKey(key), isFalse);

      const newestResponse = StoreApiResponse(
        data: [
          {'id': 9},
        ],
      );
      reads[2].complete(newestResponse);
      expect(
        await Future.wait([newest, newestShared]),
        everyElement(same(newestResponse)),
      );
      expect((await cache.get(path)).data, newestResponse.data);
      expect(reader.calls, 3);
    },
  );

  test(
    'published catalog invalidation fetches fresh data and cache-busters do not duplicate entries',
    () async {
      final reader = Reader();
      final cache = PublicCatalogCache(reader, store: 'store');
      await cache.get(path, queryParameters: {'_mobile_cache_bust': 1});
      reader.read = () async => const StoreApiResponse(
        data: [
          {'id': 9},
        ],
        statusCode: 200,
      );
      cache.invalidate();
      expect(
        (await cache.get(
          path,
          queryParameters: {'_mobile_cache_bust': 2},
        )).data,
        [
          {'id': 9},
        ],
      );
      expect(reader.calls, 2);
      reader.read = () async => throw offline;
      cache.invalidate();
      expect((await cache.get(path)).data, [
        {'id': 9},
      ]);
      const gone = StoreApiException(
        kind: StoreApiFailureKind.notFound,
        message: 'gone',
      );
      reader.read = () async => throw gone;
      cache.invalidate();
      await expectLater(cache.get(path), throwsA(same(gone)));
    },
  );

  test(
    'cold read coalesces and persisted catalog opens immediately after restart offline',
    () async {
      final reader = Reader();
      final first = PublicCatalogCache(reader, store: 'https://one.example');
      await Future.wait([first.get(path), first.get(path)]);
      expect(reader.calls, 1);
      // Restart after the asynchronous optional cache write has settled.
      await Future<void>.delayed(Duration.zero);
      final wait = Completer<StoreApiResponse>();
      reader.read = () => wait.future;
      final restarted = PublicCatalogCache(
        reader,
        store: 'https://one.example',
      );
      final response = await restarted
          .get(path)
          .timeout(const Duration(seconds: 1));
      expect(response.data, [
        {'id': 7},
      ]);
      expect(reader.calls, 2);
      wait.completeError(offline);
      await Future<void>.delayed(Duration.zero);
      expect((await restarted.get(path)).data, response.data);
      expect(reader.calls, 2);
    },
  );

  test(
    'store, search, filters and locale stay isolated; recovery updates cached data',
    () async {
      final reader = Reader();
      var now = DateTime(2026);
      final cache = PublicCatalogCache(
        reader,
        store: 'https://one.example',
        now: () => now,
      );
      await cache.get(path, queryParameters: {'search': 'bath'});
      reader.read = () async => throw offline;
      await expectLater(
        cache.get(path, queryParameters: {'search': 'toy'}),
        throwsA(same(offline)),
      );
      await expectLater(
        PublicCatalogCache(
          reader,
          store: 'https://two.example',
        ).get(path, queryParameters: {'search': 'bath'}),
        throwsA(same(offline)),
      );
      now = now.add(const Duration(minutes: 2));
      reader.read = () async => const StoreApiResponse(
        data: [
          {'id': 8},
        ],
        statusCode: 200,
      );
      expect(
        (await cache.get(path, queryParameters: {'search': 'bath'})).data,
        [
          {'id': 7},
        ],
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(
        (await cache.get(path, queryParameters: {'search': 'bath'})).data,
        [
          {'id': 8},
        ],
      );
    },
  );

  test(
    'private operations are never cached; expired browsing data is not reused',
    () async {
      final reader = Reader();
      var now = DateTime(2026);
      final cache = PublicCatalogCache(
        reader,
        store: 'https://one.example',
        now: () => now,
      );
      for (final private in [
        '/wp-json/wc/store/v1/cart',
        '/wp-json/wc/store/v1/checkout',
        '/wp-json/mobishop/v1/customer',
      ]) {
        await cache.get(private);
        await cache.get(private);
      }
      expect(reader.calls, 6);
      await cache.get(path);
      now = now.add(const Duration(days: 8));
      reader.read = () async => throw offline;
      await expectLater(cache.get(path), throwsA(same(offline)));
    },
  );

  test(
    'background authorization or removed resource evicts its cached copy',
    () async {
      final reader = Reader();
      await PublicCatalogCache(reader, store: 'store').get(path);
      await Future<void>.delayed(Duration.zero);
      const gone = StoreApiException(
        kind: StoreApiFailureKind.notFound,
        message: 'gone',
      );
      reader.read = () async => throw gone;
      final cache = PublicCatalogCache(reader, store: 'store');
      await cache.get(path);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await expectLater(cache.get(path), throwsA(same(gone)));
    },
  );
}
