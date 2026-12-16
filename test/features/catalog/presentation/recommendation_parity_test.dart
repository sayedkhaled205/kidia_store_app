import 'dart:async';

import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/data/repositories/cms_preview_catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_change_source.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_card.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_recommendations.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/product/presentation/product_detail_screen.dart';
import 'package:mobishop_store_app/features/wishlist/presentation/wishlist_screen.dart';

import '../../product/support/product_test_data.dart';
import '../../wishlist/support/wishlist_test_data.dart'
    show FakeWishlistRepository, FakeWishlistCatalogRepository, catalogPage;

class _ChangingCatalog extends FakeWishlistCatalogRepository
    implements CatalogChangeSource {
  final changes = StreamController<int>.broadcast();
  @override
  Stream<int> get catalogChanges => changes.stream;
}

CatalogProduct _item(int id) => CatalogProduct(
  id: id,
  name: 'Item $id',
  slug: 'item-$id',
  type: 'simple',
  prices: testMoney,
  categories: const [CatalogCategory(id: 7, name: 'Kids', slug: 'kids')],
);

Future<void> _showRelated(
  WidgetTester tester,
  FakeWishlistCatalogRepository repo, {
  int current = 90,
  int limit = 12,
  bool enabled = true,
  String? source,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        cmsPageLayoutProvider.overrideWith(
          (ref, page) async => CmsPageLayout.fallback(page),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CatalogRecommendations(
              repository: repo,
              relatedTo: _item(current),
              settings: CmsPageComponent(
                id: 'related_products',
                type: 'related_products',
                enabled: enabled,
                settings: {'limit': limit, 'source': ?source},
              ),
              horizontalPadding: 0,
              cardBuilder: (item, fit) => Text('result-${item.id}'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Iterable<String?> _resultTexts(WidgetTester tester) => tester
    .widgetList<Text>(find.textContaining('result-'))
    .map((item) => item.data);

void main() {
  testWidgets('recommendations remove hidden products and release listeners', (
    tester,
  ) async {
    final repository = _ChangingCatalog();
    addTearDown(repository.changes.close);
    var visible = true;
    repository.onGetProducts = (query) async =>
        catalogPage([if (visible) _item(1), _item(2)]);
    await _showRelated(tester, repository, source: 'category');
    expect(_resultTexts(tester), ['result-1', 'result-2']);
    visible = false;
    repository.changes.add(1);
    await tester.pumpAndSettle();
    expect(_resultTexts(tester), ['result-2']);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(repository.changes.hasListener, isFalse);
  });

  testWidgets(
    'sparse category appears before one bounded popularity fill, excluding duplicates and current',
    (tester) async {
      final delayed = Completer<CatalogPage<CatalogProduct>>();
      final repository = FakeWishlistCatalogRepository(
        onGetProducts: (query) async {
          if (query.categoryIds.isNotEmpty) {
            return catalogPage([_item(1), _item(2), _item(2), _item(90)]);
          }
          return delayed.future;
        },
      );
      await _showRelated(tester, repository);
      expect(_resultTexts(tester), ['result-1', 'result-2']);
      expect(repository.productQueries, hasLength(2));
      final category = repository.productQueries.first;
      expect(category.categoryIds, [7]);
      expect(category.excludeIds, [90]);
      final fill = repository.productQueries.last;
      expect(fill.categoryIds, isEmpty);
      expect(fill.excludeIds, [90, 1, 2]);
      expect(fill.perPage, 12);
      expect(fill.sort, CatalogSort.popularity);
      delayed.complete(
        catalogPage([
          _item(90),
          _item(2),
          for (var id = 3; id <= 12; id++) _item(id),
        ]),
      );
      await tester.pumpAndSettle();
      expect(_resultTexts(tester), List.generate(12, (i) => 'result-${i + 1}'));
      expect(repository.productQueries, hasLength(2));
    },
  );

  testWidgets(
    'a failed fill keeps the category results without a retry or loop',
    (tester) async {
      final repository = FakeWishlistCatalogRepository(
        onGetProducts: (query) async {
          if (query.categoryIds.isEmpty) throw StateError('fill unavailable');
          return catalogPage([_item(9)]);
        },
      );
      await _showRelated(tester, repository);
      expect(_resultTexts(tester), ['result-9']);
      expect(find.byKey(const Key('related-products-retry')), findsNothing);
      expect(repository.productQueries, hasLength(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'empty category fills to merchant limit and ignores late results for a previous product',
    (tester) async {
      final delayed = Completer<CatalogPage<CatalogProduct>>();
      final repository = FakeWishlistCatalogRepository(
        onGetProducts: (query) async {
          if (query.categoryIds.isNotEmpty) return catalogPage([]);
          if (query.excludeIds.contains(90)) return delayed.future;
          return catalogPage([_item(1), _item(2), _item(3), _item(4)]);
        },
      );
      await _showRelated(tester, repository, limit: 3);
      await _showRelated(tester, repository, current: 91, limit: 3);
      expect(_resultTexts(tester), ['result-1', 'result-2', 'result-3']);
      delayed.complete(catalogPage([_item(99)]));
      await tester.pumpAndSettle();
      expect(_resultTexts(tester), ['result-1', 'result-2', 'result-3']);
      expect(repository.productQueries, hasLength(4));
      expect(repository.productQueries.every((q) => q.perPage == 3), isTrue);
    },
  );

  testWidgets(
    'no unnecessary fill for complete categories, disabled blocks or explicitly configured sources',
    (tester) async {
      final repository = FakeWishlistCatalogRepository(
        onGetProducts: (query) async =>
            catalogPage([for (var id = 1; id <= 12; id++) _item(id)]),
      );
      await _showRelated(tester, repository, enabled: false);
      expect(repository.productQueries, isEmpty);
      await _showRelated(tester, repository);
      expect(repository.productQueries, hasLength(1));
      expect(_resultTexts(tester), hasLength(12));
      repository.onGetProducts = (query) async => catalogPage([_item(2)]);
      await _showRelated(tester, repository, source: 'category');
      expect(repository.productQueries, hasLength(2));
      expect(_resultTexts(tester), ['result-2']);
    },
  );

  test(
    'all wishlist states and product have the same default recommendations',
    () {
      final wishlist = CmsPageLayout.fallback('wishlist');
      final product = CmsPageLayout.fallback(
        'product',
      ).element('related_products');
      for (final state in ['sign_in', 'empty', 'products']) {
        final component = wishlist.element('${state}_recommendations');
        expect(component.number('limit', 0), 12);
        expect(component.settings, product.settings);
      }
    },
  );

  test('preview applies brands and exclusions before pagination', () async {
    const brand = {'id': 7, 'name': 'Atlas', 'slug': 'atlas'};
    final repository = CmsPreviewCatalogRepository(
      live: false,
      catalog: () async => {
        'products': [
          {
            'id': 1,
            'brands': [brand],
          },
          {
            'id': 2,
            'brands': [
              {'id': 8, 'name': 'Other'},
            ],
          },
          {'id': 3},
          {
            'id': 4,
            'extensions': {
              'mobishop_cms': {
                'brands': [brand],
              },
            },
          },
          {
            'id': 5,
            'brands': [brand],
          },
        ],
      },
    );
    Future<CatalogPage<CatalogProduct>> page(int number) {
      return repository.getProducts(
        CatalogProductQuery(
          page: number,
          perPage: 1,
          excludeIds: [1],
          brandIds: [7],
        ),
      );
    }

    final first = await page(1);
    expect(first.items.single.id, 4);
    expect(first.items.single.brands.single.name, 'Atlas');
    expect(first.hasNextPage, isTrue);
    final second = await page(2);
    expect(second.items.single.id, 5);
    expect(second.hasNextPage, isFalse);
  });

  test(
    'preview filters the current product before slicing its first twelve',
    () async {
      final repo = CmsPreviewCatalogRepository(
        live: false,
        catalog: () async => {
          'products': [
            for (var i = 1; i <= 13; i++) {'id': i},
          ],
        },
      );
      final page = await repo.getProducts(
        CatalogProductQuery(perPage: 12, excludeIds: [1]),
      );
      expect(
        page.items.map((item) => item.id),
        List.generate(12, (i) => i + 2),
      );
      expect(page.hasNextPage, isFalse);
    },
  );

  for (final locale in ['en', 'ar']) {
    for (final shared in [true, false]) {
      testWidgets(
        'Product uses exact Wishlist heading and card geometry ($locale shared=$shared)',
        (tester) async {
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final repository = ProductFakeCatalogRepository()
            ..relatedProducts = [
              for (var i = 1; i <= 15; i++)
                CatalogProduct(
                  id: i,
                  name: 'Item $i',
                  slug: 'item-$i',
                  type: 'simple',
                  prices: testMoney,
                ),
            ];

          CmsPageLayout layout(String page) {
            if (page == 'catalog') {
              return CmsPageLayout.fromJson({
                'page': 'catalog',
                'elements': [
                  {
                    'id': 'product_grid',
                    'settings': {
                      'share_style_across_app': shared,
                      'image_ratio': .9,
                      'price_size': 16,
                      'show_name': false,
                      'show_price': true,
                      'show_rating': false,
                      'show_badge': false,
                      'show_regular_price': false,
                    },
                  },
                ],
              });
            }
            final wishlist = page == 'wishlist';
            final selected = wishlist
                ? 'empty_recommendations'
                : 'related_products';
            final base = CmsPageLayout.fallback(page);
            return CmsPageLayout(
              page: page,
              header: base.header,
              footer: base.footer,
              settings: {'content_horizontal_padding': wishlist ? 0 : 16},
              elements: [
                for (final element in base.elements)
                  CmsPageComponent(
                    id: element.id,
                    type: element.type,
                    enabled: element.id == selected,
                    settings: {
                      if (wishlist) ...{
                        'title_size': 18,
                        'title_weight': '700',
                        'section_padding': 16,
                        'title_bottom_spacing': 18,
                        'limit': 12,
                      },
                      'columns': 2,
                      'gap': 8,
                      'image_ratio': .9,
                      'show_regular_price': false,
                      'show_name': false,
                      'show_rating': false,
                      'show_badge': false,
                      'price_size': 16,
                    },
                  ),
              ],
            );
          }

          Future<List<Rect>> measure(bool wishlist) async {
            await tester.pumpWidget(
              ProviderScope(
                key: UniqueKey(),
                overrides: [
                  cmsPageLayoutProvider.overrideWith(
                    (ref, page) async => layout(page),
                  ),
                ],
                child: MaterialApp(
                  locale: Locale(locale),
                  supportedLocales: const [Locale('en'), Locale('ar')],
                  localizationsDelegates: GlobalMaterialLocalizations.delegates,
                  home: wishlist
                      ? WishlistScreen(
                          repository: FakeWishlistRepository(),
                          catalogRepository: repository,
                        )
                      : ProductDetailScreen(
                          productId: repository.product.id,
                          repository: repository,
                        ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final section = find.byType(CatalogRecommendations);
            final title = find.descendant(
              of: section,
              matching: find.text(
                locale == 'ar' ? 'قد يعجبك أيضًا' : 'You may also like',
              ),
            );
            expect(tester.widget<Text>(title).style!.fontSize, 18);
            expect(
              tester.widget<Text>(title).style!.fontWeight,
              FontWeight.w700,
            );
            final cards = find.descendant(
              of: section,
              matching: find.byType(CatalogProductCard),
            );
            expect(cards, findsNWidgets(12));
            final origin = Offset(0, tester.getTopLeft(title).dy);
            final rects = [
              tester.getRect(title).shift(-origin),
              for (var i = 0; i < 12; i++)
                tester.getRect(cards.at(i)).shift(-origin),
            ];
            expect(rects[1].top - rects[0].bottom, closeTo(18, .1));
            expect(tester.takeException(), isNull);
            return rects;
          }

          for (final width in [320.0, 390.0, 430.0]) {
            await tester.binding.setSurfaceSize(Size(width, 3600));
            final reference = await measure(true);
            final actual = await measure(false);
            for (var i = 0; i < reference.length; i++) {
              expect(actual[i].left, closeTo(reference[i].left, .01));
              expect(actual[i].top, closeTo(reference[i].top, .01));
              expect(actual[i].width, closeTo(reference[i].width, .01));
              expect(actual[i].height, closeTo(reference[i].height, .01));
            }
            expect(actual[1].width, closeTo((width - 32 - 8) / 2, .01));
          }
          expect(
            repository.relatedQueries.every((q) => q.perPage == 12),
            isTrue,
          );
        },
      );
    }
  }
}
