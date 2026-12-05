import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_design_hydration58.dart';
import 'package:mobishop_store_app/features/catalog/data/repositories/shopify_catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/data/repositories/odoo_catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/data/shopify/shopify_catalog_gateway.dart';
import 'package:mobishop_store_app/features/catalog/data/odoo/odoo_catalog_gateway.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_pagination_footer.dart';
import 'package:mobishop_store_app/features/home/data/models/home_block_model.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/kids_home_product_feed.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';

CatalogProduct product(int id) => CatalogProduct(
  id: id,
  name: 'Item $id',
  slug: 'item-$id',
  type: 'simple',
  isInStock: true,
  prices: const CatalogMoney(
    currencyCode: 'USD',
    currencySymbol: r'$',
    currencyMinorUnit: 2,
    priceMinor: '2500',
  ),
);
ShopifyProductRecord record(int id) => ShopifyProductRecord(
  product: product(id),
  selectedVariantId: null,
  variants: null,
  requiresSellingPlan: false,
);

class ShopifyGateway implements ShopifyCatalogGateway {
  final requests = <({int first, String? after, ShopifyCatalogSort sort})>[];
  final details = <int>[];
  int active = 0, maxActive = 0;
  @override
  Future<ShopifyCursorPage<ShopifyProductRecord>> getProducts({
    int first = 20,
    String? after,
    String search = '',
    ShopifyCatalogSort sort = ShopifyCatalogSort.newest,
    int? collectionId,
  }) async {
    requests.add((first: first, after: after, sort: sort));
    final offset = after == null ? 0 : int.parse(after.split(':').last);
    return ShopifyCursorPage(
      items: List.generate(first, (i) => record(offset + i + 1)),
      hasNextPage: offset + first < 40,
      hasPreviousPage: offset > 0,
      startCursor: '$first:$offset',
      endCursor: '$first:${offset + first}',
    );
  }

  @override
  Future<ShopifyProductRecord> getProduct(
    int id, {
    int variantFirst = 50,
    String? variantAfter,
  }) async {
    details.add(id);
    active++;
    if (active > maxActive) maxActive = active;
    await Future<void>.value();
    active--;
    return record(id);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class OdooGateway implements OdooCatalogGateway {
  final requests = <({int page, int size, bool newest})>[];
  final details = <int>[];
  int active = 0, maxActive = 0;
  @override
  Future<CatalogPage<CatalogProduct>> getProducts({
    int page = 1,
    int perPage = 20,
    String search = '',
    int? categoryId,
    bool newest = false,
  }) async {
    requests.add((page: page, size: perPage, newest: newest));
    return CatalogPage(
      items: List.generate(
        perPage,
        (i) => product((page - 1) * perPage + i + 1),
      ),
      page: page,
      perPage: perPage,
      totalItems: 40,
      totalPages: (40 / perPage).ceil(),
    );
  }

  @override
  Future<CatalogProduct> getProduct(int id) async {
    details.add(id);
    active++;
    if (active > maxActive) maxActive = active;
    await Future<void>.value();
    active--;
    return product(id);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> data({String mode = 'load_more', bool manual = false}) => {
  'limit': 'all',
  'source': manual ? 'manual' : 'latest',
  'product_ids': '9,7,3,8,2,6,1',
  'catalog_settings': {
    'products_per_page': 3,
    'pagination_mode': mode,
    'quick_add_enabled': false,
    'show_wishlist': false,
  },
  'items': <dynamic>[],
};
Future<ProductGridBlock> hydrate(
  CatalogRepository repo, {
  String mode = 'load_more',
  bool manual = false,
}) async {
  final layout = await hydrateSavedHome58(
    {
      'version': 1,
      'page': 'home',
      'locale': 'en',
      'updated_at': '2026-12-04T00:00:00Z',
      'blocks': [
        {
          'id': 'grid',
          'type': 'product_grid',
          'enabled': true,
          'data': data(mode: mode, manual: manual),
          // Deliberately omit sort to exercise the canonical default name order.
          'catalog_query': {
            'kind': 'products',
            'mode': manual ? 'ids' : 'all',
            'limit': manual ? 7 : 20,
            if (manual) 'ids': [9, 7, 3, 8, 2, 6, 1],
          },
        },
      ],
    },
    repo,
    locale: 'en',
  );
  return layout.blocks.single as ProductGridBlock;
}

Future<void> pump(
  WidgetTester tester,
  CatalogRepository repo,
  ScrollController scroll,
  ProductGridBlock block,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [catalogRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            controller: scroll,
            child: KidsHomeProductFeed(
              block: block,
              scrollController: scroll,
              onAction: (_) {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

CatalogPaginationFooter footer(WidgetTester t) =>
    t.widget(find.byType(CatalogPaginationFooter));
List<int> shown(WidgetTester t) => t
    .widget<ProductGridBlockWidget>(find.byType(ProductGridBlockWidget))
    .block
    .items
    .map((p) => p.id)
    .toList();

void main() {
  testWidgets(
    'real Shopify repository establishes page-size cursor and retains name default',
    (tester) async {
      final gateway = ShopifyGateway();
      final repo = ShopifyCatalogRepository(gateway: gateway);
      final b = await hydrate(repo);
      final scroll = ScrollController();
      await pump(tester, repo, scroll, b);
      footer(tester).onLoadMore();
      await tester.pumpAndSettle();
      expect(gateway.requests.map((r) => (r.first, r.after)), [
        (3, null),
        (3, '3:3'),
      ]);
      expect(
        gateway.requests.every((r) => r.sort == ShopifyCatalogSort.name),
        isTrue,
      );
      expect(shown(tester), [1, 2, 3, 4, 5, 6]);
      expect(footer(tester).state.loadMoreError, isNull);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
      repo.dispose();
    },
  );
  testWidgets(
    'real Shopify Home continuation survives a new seed and Catalog reopening page 1',
    (tester) async {
      final gateway = ShopifyGateway();
      final repo = ShopifyCatalogRepository(gateway: gateway);
      final scroll = ScrollController();
      final seeded = await hydrate(repo);
      await pump(tester, repo, scroll, seeded);
      footer(tester).onLoadMore();
      await tester.pumpAndSettle();
      expect(shown(tester), [1, 2, 3, 4, 5, 6]);

      final fresh = await hydrate(repo);
      await pump(tester, repo, scroll, fresh);
      // Catalog uses its own shared repository session for these exact filters.
      await repo.getProducts(
        CatalogProductQuery(perPage: 3, sort: CatalogSort.name),
      );
      footer(tester).onLoadMore();
      await tester.pumpAndSettle();
      expect(gateway.requests.map((r) => r.after), [
        null,
        '3:3',
        null,
        null,
        '3:6',
      ]);
      expect(shown(tester), List.generate(9, (i) => i + 1));
      expect(footer(tester).state.loadMoreError, isNull);

      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
      await repo.dispose();
    },
  );

  testWidgets(
    'real Odoo repository keeps hydration and subsequent page order equal',
    (tester) async {
      final gateway = OdooGateway();
      final repo = OdooCatalogRepository(gateway: gateway);
      final b = await hydrate(repo);
      final scroll = ScrollController();
      await pump(tester, repo, scroll, b);
      footer(tester).onLoadMore();
      await tester.pumpAndSettle();
      expect(gateway.requests.map((r) => (r.page, r.size, r.newest)), [
        (1, 3, false),
        (2, 3, false),
      ]);
      expect(shown(tester), [1, 2, 3, 4, 5, 6]);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    },
  );
  for (final platform in ['shopify', 'odoo']) {
    for (final complete in [true, false]) {
      testWidgets(
        'manual numbers preserve selected order with $platform seed complete=$complete',
        (tester) async {
          final sg = ShopifyGateway();
          final og = OdooGateway();
          final CatalogRepository repo = platform == 'shopify'
              ? ShopifyCatalogRepository(gateway: sg)
              : OdooCatalogRepository(gateway: og);
          final b = complete
              ? await hydrate(repo, manual: true, mode: 'numbers')
              : HomeBlockModel.fromJson({
                      'id': 'grid',
                      'type': 'product_grid',
                      'enabled': true,
                      'data': data(manual: true, mode: 'numbers'),
                    })
                    as ProductGridBlock;
          final expected = platform == 'shopify' ? sg.details : og.details;
          expect(expected, complete ? [9, 7, 3] : isEmpty);
          sg.details.clear();
          og.details.clear();
          sg.maxActive = 0;
          og.maxActive = 0;
          final scroll = ScrollController();
          await pump(tester, repo, scroll, b);
          expect(shown(tester), [9, 7, 3]);
          footer(tester).onLoadPage(2);
          await tester.pumpAndSettle();
          expect(shown(tester), [8, 2, 6]);
          footer(tester).onLoadPage(3);
          await tester.pumpAndSettle();
          expect(shown(tester), [1]);
          expect(footer(tester).state.totalPages, 3);
          footer(tester).onLoadPage(1);
          await tester.pumpAndSettle();
          expect(shown(tester), [9, 7, 3]);
          expect(sg.requests, isEmpty);
          expect(og.requests, isEmpty);
          final details = platform == 'shopify' ? sg.details : og.details;
          expect(details, complete ? [8, 2, 6, 1] : [9, 7, 3, 8, 2, 6, 1]);
          expect(
            platform == 'shopify' ? sg.maxActive : og.maxActive,
            lessThanOrEqualTo(3),
          );
          expect(footer(tester).state.loadMoreError, isNull);
          await tester.pumpWidget(const SizedBox());
          scroll.dispose();
          if (repo is ShopifyCatalogRepository) repo.dispose();
        },
      );
    }
  }
}
