import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/wishlist/application/wishlist_controller.dart';
import 'package:mobishop_store_app/features/wishlist/domain/repositories/wishlist_repository.dart';

import '../support/wishlist_test_data.dart';

void main() {
  group('WishlistController', () {
    test('an unchanged write still discovers a new authoritative saved list', () async {
      final storage = FakeWishlistRepository(ids: [1]);
      final catalog = FakeWishlistCatalogRepository(
        products: [wishlistProductOne, wishlistProductTwo],
      );
      final controller = WishlistController(
        repository: storage,
        catalogRepository: catalog,
      );
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.products.map((item) => item.id), [1]);

      storage.ids = [2];
      await storage.updateProductIds(
        (current) => current,
        optimistic: (productId: 2, saved: true),
      );
      await _waitFor(() => controller.products.any((item) => item.id == 2));
      expect(controller.products.map((item) => item.id), [2]);
      expect(controller.length, 1);
      expect(catalog.productQueries, hasLength(2));
      expect(storage.loadCalls, 2);
      expect(storage.saveCalls, 0);
    });

    test('a fresh card lookup hydrates changed saved items in the open wishlist', () async {
      final storage = FakeWishlistRepository(ids: [1]);
      final catalog = FakeWishlistCatalogRepository(
        products: [wishlistProductOne, wishlistProductTwo],
      );
      final controller = WishlistController(
        repository: storage,
        catalogRepository: catalog,
      );
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.products.map((item) => item.id), [1]);

      // Another device changed the stored wishlist. This is a fresh read
      // from a product card, not a mutation in this repository instance.
      storage.ids = [2];
      await storage.loadProductIdsForDisplay();
      await _waitFor(
        () => controller.products.any((item) => item.id == 2),
      );
      expect(controller.products.map((item) => item.id), [2]);
      expect(controller.length, 1);
      expect(catalog.productQueries, hasLength(2));
      expect(storage.loadCalls, 2, reason: 'use the fresh confirmed IDs');
    });

    test(
      'pending removal updates items and count, then restores both on failure',
      () async {
        final storage = FakeWishlistRepository(ids: [1, 2]);
        final catalog = FakeWishlistCatalogRepository(
          products: [wishlistProductOne, wishlistProductTwo],
        );
        final controller = WishlistController(
          repository: storage,
          catalogRepository: catalog,
        );
        addTearDown(controller.dispose);
        await controller.load();
        final writeStarted = Completer<void>();
        final finish = Completer<void>();
        storage.onSave = (_) async {
          writeStarted.complete();
          await finish.future;
        };

        final removal = controller.remove(1);
        await writeStarted.future;
        expect(storage.ids, [1, 2]);
        expect(controller.productIds, [2]);
        expect(controller.products.map((item) => item.id), [2]);
        expect(controller.length, 1);

        finish.completeError(StateError('fixture write failed'));
        expect(await removal, isFalse);
        expect(controller.productIds, [1, 2]);
        expect(controller.products.map((item) => item.id), [1, 2]);
        expect(controller.length, 2);
        expect(controller.mutationError, isNotEmpty);
        expect(storage.ids, [1, 2]);
      },
    );

    test('an open wishlist follows saves and removals from product cards', () async {
      final storage = FakeWishlistRepository(ids: [1]);
      final catalog = FakeWishlistCatalogRepository(
        products: [wishlistProductOne, wishlistProductTwo]);
      final controller = WishlistController(
        repository: storage, catalogRepository: catalog);
      addTearDown(controller.dispose);
      await controller.load();

      await storage.updateProductIds((ids) => [2, ...ids]);
      await _waitFor(() => controller.products.length == 2);
      expect(controller.products.map((p) => p.id), [2, 1]);
      await storage.updateProductIds((ids) => ids.where((id) => id != 2).toList());
      await _waitFor(() => controller.products.length == 1);
      expect(controller.products.single.id, 1);
    });

    test('own mutations do not add redundant catalog hydration requests', () async {
      final storage = FakeWishlistRepository(ids: [1]);
      final catalog = FakeWishlistCatalogRepository();
      final controller = WishlistController(
        repository: storage, catalogRepository: catalog);
      addTearDown(controller.dispose);
      await controller.load();
      await controller.add(2, product: wishlistProductTwo);
      await controller.remove(1);
      await Future<void>.delayed(Duration.zero);
      expect(controller.products.map((p) => p.id), [2]);
      expect(catalog.productQueries, hasLength(1));
    });

    test('disposed wishlist does not reload after another screen saves', () async {
      final storage = FakeWishlistRepository(ids: [1]);
      final catalog = FakeWishlistCatalogRepository();
      final controller = WishlistController(
        repository: storage, catalogRepository: catalog);
      await controller.load();
      controller.dispose();
      await storage.updateProductIds((ids) => [2, ...ids]);
      await Future<void>.delayed(Duration.zero);
      expect(catalog.productQueries, hasLength(1));
    });

    test('removal during external hydration still shows the new saved product', () async {
      final pending = Completer<CatalogPage<CatalogProduct>>();
      final storage = FakeWishlistRepository(ids: [1]);
      var calls = 0;
      final catalog = FakeWishlistCatalogRepository(onGetProducts: (query) async {
        calls++;
        if (calls == 2) return pending.future;
        return catalogPage(calls == 1
          ? [wishlistProductOne] : [wishlistProductTwo]);
      });
      final controller = WishlistController(
        repository: storage, catalogRepository: catalog);
      addTearDown(controller.dispose);
      await controller.load();
      await storage.updateProductIds((ids) => [2, ...ids]);
      await _waitFor(() => calls == 2);
      expect(await controller.remove(1), isTrue);
      await _waitFor(() => controller.products.length == 1);
      expect(controller.products.single.id, 2);
      pending.complete(catalogPage([wishlistProductTwo, wishlistProductOne]));
      await Future<void>.delayed(Duration.zero);
      expect(controller.products.map((p) => p.id), [2]);
      expect(storage.ids, [2]);
    });

    test('failed removal recovers pending external hydration and keeps its error', () async {
      final pending = Completer<CatalogPage<CatalogProduct>>();
      final storage = FakeWishlistRepository(ids: [1]);
      var calls = 0;
      final catalog = FakeWishlistCatalogRepository(onGetProducts: (query) async {
        calls++;
        if (calls == 2) return pending.future;
        return catalogPage(calls == 1
          ? [wishlistProductOne] : [wishlistProductTwo, wishlistProductOne]);
      });
      final controller = WishlistController(
        repository: storage, catalogRepository: catalog);
      addTearDown(controller.dispose);
      await controller.load();
      await storage.updateProductIds((ids) => [2, ...ids]);
      await _waitFor(() => calls == 2);
      storage.onSave = (_) async => throw StateError('offline');
      expect(await controller.remove(1), isFalse);
      await _waitFor(() => controller.products.length == 2);
      pending.complete(catalogPage([wishlistProductTwo, wishlistProductOne]));
      await Future<void>.delayed(Duration.zero);
      expect(controller.products.map((p) => p.id), [2, 1]);
      expect(controller.mutationError, isNotEmpty);
      expect(storage.ids, [2, 1]);
    });

    test('failed removal also recovers a pending external ID read', () async {
      final pending = Completer<List<int>>();
      final storage = FakeWishlistRepository(ids: [1]);
      final catalog = FakeWishlistCatalogRepository(
        products: [wishlistProductOne, wishlistProductTwo]);
      final controller = WishlistController(
        repository: storage, catalogRepository: catalog);
      addTearDown(controller.dispose);
      await controller.load();
      var reads = 0;
      storage.onLoad = () async {
        reads++;
        if (reads == 2) return pending.future;
        return List<int>.of(storage.ids);
      };
      await storage.updateProductIds((ids) => [2, ...ids]);
      await _waitFor(() => reads == 2);
      storage.onSave = (_) async => throw StateError('offline');
      expect(await controller.remove(1), isFalse);
      await _waitFor(() => controller.products.length == 2);
      pending.complete([2, 1]);
      await Future<void>.delayed(Duration.zero);
      expect(controller.products.map((p) => p.id), [2, 1]);
      expect(controller.mutationError, isNotEmpty);
      expect(storage.ids, [2, 1]);
    });

    test('an add before loading preserves previously persisted items', () async {
      final storage = FakeWishlistRepository(ids: [1]);
      final controller = WishlistController(repository: storage,
        catalogRepository: FakeWishlistCatalogRepository());
      addTearDown(controller.dispose);
      expect(await controller.add(2, product: wishlistProductTwo), isTrue);
      expect(storage.ids, [2, 1]);
    });

    test('concurrent controllers merge writes and repeated toggle cancels', () async {
      final storage = FakeWishlistRepository(ids: [3]);
      final catalog = FakeWishlistCatalogRepository();
      final a = WishlistController(repository: storage, catalogRepository: catalog);
      final b = WishlistController(repository: storage, catalogRepository: catalog);
      addTearDown(a.dispose); addTearDown(b.dispose);
      await Future.wait([
        a.add(1, product: wishlistProductOne),
        b.add(2, product: wishlistProductTwo),
      ]);
      expect(storage.ids.toSet(), {1, 2, 3});
      await Future.wait([
        a.toggle(1, product: wishlistProductOne),
        b.toggle(1, product: wishlistProductOne),
      ]);
      expect(storage.ids.toSet(), {1, 2, 3});
    });

    test('catalog failure and later save do not erase stored items', () async {
      final storage = FakeWishlistRepository(ids: [1, 3]);
      final catalog = FakeWishlistCatalogRepository(
        onGetProducts: (_) async => throw StateError('offline'));
      final controller = WishlistController(repository: storage, catalogRepository: catalog);
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.status, WishlistStatus.failure);
      expect(controller.contains(1), isTrue);
      expect(await controller.add(2, product: wishlistProductTwo), isTrue);
      expect(storage.ids, [2, 1, 3]);
    });

    test('failed read prevents overwriting and a later retry succeeds', () async {
      final storage = FakeWishlistRepository(ids: [1],
        onLoad: () async => throw StateError('storage unavailable'));
      final controller = WishlistController(repository: storage,
        catalogRepository: FakeWishlistCatalogRepository());
      addTearDown(controller.dispose);
      expect(await controller.add(2, product: wishlistProductTwo), isFalse);
      expect(storage.ids, [1]); expect(storage.saveCalls, 0);
      storage.onLoad = null;
      expect(await controller.add(2, product: wishlistProductTwo), isTrue);
      expect(storage.ids, [2, 1]);
    });

    test('follows provider pagination and preserves saved ordering', () async {
      final storage = FakeWishlistRepository(ids: [2, 1]);
      final catalog = FakeWishlistCatalogRepository(onGetProducts: (query) async =>
        CatalogPage<CatalogProduct>(items: [query.page == 1 ? wishlistProductOne : wishlistProductTwo],
          page: query.page, perPage: 1, totalItems: 2, totalPages: 2));
      final controller = WishlistController(repository: storage, catalogRepository: catalog);
      addTearDown(controller.dispose);
      await controller.load();
      expect(catalog.productQueries.map((q) => q.page), [1, 2]);
      expect(controller.products.map((p) => p.id), [2, 1]);
      expect(storage.saveCalls, 0);
    });

    test(
      'hydrates include ids and preserves the locally saved order',
      () async {
        final FakeWishlistRepository wishlist = FakeWishlistRepository(
          ids: <int>[3, 1, 2, 1, -5],
        );
        final FakeWishlistCatalogRepository catalog =
            FakeWishlistCatalogRepository(
              products: const <CatalogProduct>[
                wishlistProductOne,
                wishlistProductTwo,
                wishlistProductThree,
              ],
            );
        final WishlistController controller = WishlistController(
          repository: wishlist,
          catalogRepository: catalog,
        );
        addTearDown(controller.dispose);

        await controller.load();

        expect(controller.status, WishlistStatus.ready);
        expect(controller.productIds, <int>[3, 1, 2]);
        expect(controller.products.map((CatalogProduct item) => item.id), <int>[
          3,
          1,
          2,
        ]);
        expect(catalog.productQueries, hasLength(1));
        expect(catalog.productQueries.single.includeIds, <int>[3, 1, 2]);
        expect(catalog.productQueries.single.perPage, 3);
      },
    );

    test('ignores a stale hydration response after a newer refresh', () async {
      final Completer<CatalogPage<CatalogProduct>> stale =
          Completer<CatalogPage<CatalogProduct>>();
      final Completer<CatalogPage<CatalogProduct>> fresh =
          Completer<CatalogPage<CatalogProduct>>();
      int request = 0;
      final FakeWishlistRepository wishlist = FakeWishlistRepository(
        ids: <int>[1],
      );
      final FakeWishlistCatalogRepository catalog =
          FakeWishlistCatalogRepository(
            onGetProducts: (_) => request++ == 0 ? stale.future : fresh.future,
          );
      final WishlistController controller = WishlistController(
        repository: wishlist,
        catalogRepository: catalog,
      );
      addTearDown(controller.dispose);

      final Future<void> firstLoad = controller.load();
      await _waitFor(() => catalog.productQueries.length == 1);
      wishlist.ids = <int>[2];
      final Future<void> secondLoad = controller.refresh();
      await _waitFor(() => catalog.productQueries.length == 2);

      fresh.complete(catalogPage(<CatalogProduct>[wishlistProductTwo]));
      await secondLoad;
      stale.complete(catalogPage(<CatalogProduct>[wishlistProductOne]));
      await firstLoad;

      expect(controller.productIds, <int>[2]);
      expect(controller.products.single.name, 'Classic Shirt');
    });

    test('adds, removes and toggles with persisted newest-first ids', () async {
      final FakeWishlistRepository wishlist = FakeWishlistRepository();
      final FakeWishlistCatalogRepository catalog =
          FakeWishlistCatalogRepository(
            products: const <CatalogProduct>[
              wishlistProductOne,
              wishlistProductTwo,
            ],
          );
      final WishlistController controller = WishlistController(
        repository: wishlist,
        catalogRepository: catalog,
      );
      addTearDown(controller.dispose);
      await controller.load();

      expect(await controller.add(1, product: wishlistProductOne), isTrue);
      expect(await controller.add(2), isTrue);
      expect(catalog.productDetailCalls, 1);
      expect(controller.productIds, <int>[2, 1]);
      expect(wishlist.ids, <int>[2, 1]);

      expect(await controller.toggle(2), isTrue);
      expect(controller.productIds, <int>[1]);
      expect(await controller.toggle(2, product: wishlistProductTwo), isTrue);
      expect(controller.productIds, <int>[2, 1]);
      expect(await controller.remove(1), isTrue);
      expect(controller.productIds, <int>[2]);
    });

    test(
      'rolls back a failed local removal and exposes a safe error',
      () async {
        final FakeWishlistRepository wishlist = FakeWishlistRepository(
          ids: <int>[1],
        );
        final FakeWishlistCatalogRepository catalog =
            FakeWishlistCatalogRepository(
              products: const <CatalogProduct>[wishlistProductOne],
            );
        final WishlistController controller = WishlistController(
          repository: wishlist,
          catalogRepository: catalog,
        );
        addTearDown(controller.dispose);
        await controller.load();
        wishlist.onSave = (_) async => throw StateError('disk full');

        expect(await controller.remove(1), isFalse);
        expect(controller.contains(1), isTrue);
        expect(controller.products, hasLength(1));
        expect(controller.mutationError, isNotEmpty);
      },
    );

    test('keeps unavailable saved IDs without destructive catalog cleanup', () async {
      final FakeWishlistRepository wishlist = FakeWishlistRepository(
        ids: <int>[1, 999],
      );
      final WishlistController controller = WishlistController(
        repository: wishlist,
        catalogRepository: FakeWishlistCatalogRepository(
          products: const <CatalogProduct>[wishlistProductOne],
        ),
      );
      addTearDown(controller.dispose);

      await controller.load();
      await controller.add(1, product: wishlistProductOne);

      expect(controller.productIds, <int>[1, 999]);
      expect(wishlist.ids, <int>[1, 999]);
    });

    test('uses empty and failure states without leaking invalid ids', () async {
      final FakeWishlistRepository wishlist = FakeWishlistRepository(
        ids: <int>[-1, 0],
      );
      final WishlistController controller = WishlistController(
        repository: wishlist,
        catalogRepository: FakeWishlistCatalogRepository(),
      );
      addTearDown(controller.dispose);

      await controller.load();
      expect(controller.status, WishlistStatus.empty);

      wishlist.onLoad = () async => throw StateError('read failed');
      await controller.load();
      expect(controller.status, WishlistStatus.failure);
      expect(controller.loadError, isNotEmpty);
    });
  });
}

Future<void> _waitFor(bool Function() condition) async {
  for (int attempt = 0; attempt < 50; attempt++) {
    if (condition()) {
      return;
    }
    await Future<void>.delayed(Duration.zero);
  }
  fail('Timed out waiting for an asynchronous test condition.');
}
