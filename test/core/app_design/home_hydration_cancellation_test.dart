// Public Home reads must stop queued work when their provider is superseded.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_design_bundle58.dart';
import 'package:mobishop_store_app/core/app_design/app_design_providers58.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';

import 'app_design_fixture58.dart';

const _empty = CatalogPage<CatalogProduct>(
  items: [],
  page: 1,
  perPage: 12,
  totalItems: 0,
  totalPages: 0,
);

class _PendingCatalog implements CatalogRepository {
  final requests = <Completer<CatalogPage<CatalogProduct>>>[];
  final queries = <CatalogProductQuery>[];
  var active = 0;
  var maximumActive = 0;
  @override
  Future<CatalogPage<CatalogProduct>> getProducts(CatalogProductQuery query) {
    queries.add(query);
    active++;
    if (active > maximumActive) maximumActive = active;
    final request = Completer<CatalogPage<CatalogProduct>>();
    requests.add(request);
    return request.future.whenComplete(() => active--);
  }

  // Complete already-running fake reads, including unexpected queued work, so
  // assertion failures do not leave unsettled asynchronous fixture operations.
  Future<void> drain() async {
    for (var round = 0; round < 10; round++) {
      final pending = requests.where((r) => !r.isCompleted).toList();
      if (pending.isEmpty) return;
      for (final request in pending) {
        request.complete(_empty);
      }
      await pumpEventQueue();
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AppDesignBundle58 _sixDifferentSections({int firstCategory = 1}) {
  final value = appDesignFixture58();
  final home = appDesignMap58(value['home']);
  final original = appDesignMap58((home['blocks'] as List)[1]);
  home['blocks'] = [
    (home['blocks'] as List).first,
    for (var i = 1; i <= 6; i++)
      {
        ...original,
        'id': 'section-$i',
        'catalog_query': {
          'kind': 'products',
          'mode': 'category',
          'category_id': firstCategory + i - 1,
          'limit': 12,
          'sort': 'newest',
        },
      },
  ];
  return AppDesignBundle58.fromEncoded(
    appDesignRawEncoded58(value),
    platform: CommercePlatform.odoo,
    storeOrigin: Uri.parse(appDesignOrigin58),
  );
}

void _continuationTests() {
  test(
    'active Home still loads all six sections with three reads at a time',
    () async {
      final catalog = _PendingCatalog();
      final container = ProviderContainer(
        overrides: [
          portableAppDesign58Provider.overrideWithValue(
            _sixDifferentSections(),
          ),
          catalogRepositoryProvider.overrideWithValue(catalog),
          homeImageDownloadProvider.overrideWithValue((_) async {}),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        homeLayoutProvider('en'),
        (_, _) {},
      );
      addTearDown(subscription.close);
      await pumpEventQueue();
      expect(catalog.queries.map((q) => q.categoryIds.single), [1, 2, 3]);
      final layout = container.read(homeLayoutProvider('en').future);
      await catalog.drain();
      final result = await layout;
      expect(catalog.queries.map((q) => q.categoryIds.single), [
        1,
        2,
        3,
        4,
        5,
        6,
      ]);
      expect(catalog.maximumActive, 3);
      expect(catalog.active, 0);
      expect(
        catalog.queries.every((q) => q.page == 1 && q.perPage == 12),
        true,
      );
      expect(result.blocks.whereType<ProductGridBlock>().length, 6);
      expect(container.read(homeLayoutProvider('en')).hasError, false);
    },
  );

  for (final replacement in ['publication', 'repository']) {
    test(
      'changing $replacement stops old queued reads and loads the new Home',
      () async {
        final oldCatalog = _PendingCatalog();
        final newCatalog = replacement == 'repository'
            ? _PendingCatalog()
            : oldCatalog;
        final oldDesign = _sixDifferentSections();
        final newDesign = replacement == 'publication'
            ? _sixDifferentSections(firstCategory: 101)
            : oldDesign;
        final container = ProviderContainer(
          overrides: [
            portableAppDesign58Provider.overrideWithValue(oldDesign),
            catalogRepositoryProvider.overrideWithValue(oldCatalog),
            homeImageDownloadProvider.overrideWithValue((_) async {}),
          ],
        );
        addTearDown(container.dispose);
        final subscription = container.listen(
          homeLayoutProvider('en'),
          (_, _) {},
        );
        addTearDown(subscription.close);
        await pumpEventQueue();
        expect(oldCatalog.queries.map((q) => q.categoryIds.single), [1, 2, 3]);
        final oldRequests = oldCatalog.requests.toList();
        container.updateOverrides([
          portableAppDesign58Provider.overrideWithValue(newDesign),
          catalogRepositoryProvider.overrideWithValue(newCatalog),
          homeImageDownloadProvider.overrideWithValue((_) async {}),
        ]);
        await pumpEventQueue();
        final newLayout = container.read(homeLayoutProvider('en').future);
        for (final request in oldRequests) {
          request.complete(_empty);
        }
        await pumpEventQueue();
        expect(
          oldCatalog.queries
              .where((q) => q.categoryIds.single < 100)
              .map((q) => q.categoryIds.single),
          [1, 2, 3],
          reason: 'Replaced hydration must not release queued old sections.',
        );
        await newCatalog.drain();
        final result = await newLayout;
        final first = replacement == 'publication' ? 101 : 1;
        final newQueries = newCatalog.queries.where(
          (q) => replacement == 'repository' || q.categoryIds.single >= 100,
        );
        expect(
          newQueries.map((q) => q.categoryIds.single),
          List.generate(6, (i) => first + i),
        );
        expect(result.blocks.whereType<ProductGridBlock>().length, 6);
        expect(container.read(homeLayoutProvider('en')).hasError, false);
        expect(oldCatalog.active, 0);
        expect(newCatalog.active, 0);
      },
    );
  }
}

void main() {
  _continuationTests();
  test(
    'disposing Home does not start remaining queued section requests',
    () async {
      final catalog = _PendingCatalog();
      final container = ProviderContainer(
        overrides: [
          portableAppDesign58Provider.overrideWithValue(
            _sixDifferentSections(),
          ),
          catalogRepositoryProvider.overrideWithValue(catalog),
          // Exercise catalog scheduling, never initiate static-image downloads.
          homeImageDownloadProvider.overrideWithValue((_) async {}),
        ],
      );
      final subscription = container.listen(
        homeLayoutProvider('en'),
        (_, _) {},
      );
      await pumpEventQueue();
      expect(catalog.queries.map((q) => q.categoryIds.single), [1, 2, 3]);
      subscription.close();
      container.dispose();
      // Already-running requests may finish; waiting sections should not begin.
      for (final request in catalog.requests.toList()) {
        request.complete(_empty);
      }
      await pumpEventQueue();
      final startedAfterDisposal = catalog.queries
          .skip(3)
          .map((q) => q.categoryIds.single)
          .toList();
      await catalog.drain();
      expect(
        startedAfterDisposal,
        isEmpty,
        reason:
            'Disposed Home must not launch section reads that had not started.',
      );
    },
  );
}
