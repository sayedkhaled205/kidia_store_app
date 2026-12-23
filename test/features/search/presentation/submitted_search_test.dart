import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/search/presentation/catalog_search_launcher.dart';
import 'package:mobishop_store_app/features/search/presentation/search_screen.dart';

import '../../wishlist/support/wishlist_test_data.dart';

void main() {
  testWidgets(
    'search opens with the themed focus outline and paints the first edit',
    (tester) async {
      const focused = OutlineInputBorder(
        borderSide: BorderSide(color: Colors.indigo, width: 2),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            inputDecorationTheme: const InputDecorationTheme(
              enabledBorder: OutlineInputBorder(),
              focusedBorder: focused,
            ),
          ),
          home: const Scaffold(),
        ),
      );
      final dialog = showCatalogSearch(tester.element(find.byType(Scaffold)));
      await tester.pump();

      final frame = find.byKey(const Key('catalog-search-field-frame'));
      expect(tester.widget<SizedBox>(frame).child, isA<RepaintBoundary>());
      final decoration = tester
          .widget<InputDecorator>(find.byType(InputDecorator))
          .decoration;
      expect(decoration.enabledBorder, focused);
      expect(decoration.focusedBorder, focused);

      await tester.pumpAndSettle();
      final input = tester.widget<EditableText>(find.byType(EditableText));
      expect(input.focusNode.hasFocus, isTrue);
      tester.testTextInput.enterText('ب');
      await tester.pump();
      expect(find.text('ب'), findsOneWidget);
      expect(input.focusNode.hasFocus, isTrue);

      await tester.tapAt(const Offset(20, 200));
      await tester.pumpAndSettle();
      expect(frame, findsNothing);
      await dialog;
    },
  );

  testWidgets(
    'submit starts one scoped read before route build and preserves retry',
    (tester) async {
      var resultPageBuilt = false;
      final startedAfterBuild = <bool>[];
      final catalog = FakeWishlistCatalogRepository(
        onGetProducts: (query) async {
          startedAfterBuild.add(resultPageBuilt);
          if (startedAfterBuild.length == 1) throw StateError('offline');
          return catalogPage([]);
        },
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: TextButton(
                onPressed: () => showCatalogSearch(context),
                child: const Text('Open search'),
              ),
            ),
          ),
          GoRoute(
            path: '/search',
            builder: (_, state) {
              resultPageBuilt = true;
              return SearchScreen(
                initialQuery: state.uri.queryParameters['q']!,
              );
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogRepositoryProvider.overrideWithValue(catalog),
            cartBadgeCountProvider.overrideWithValue(0),
            cmsPageLayoutProvider.overrideWith((ref, page) {
              final base = CmsPageLayout.fallback(page);
              if (page != 'catalog') return base;
              return CmsPageLayout(
                page: page,
                header: base.header,
                footer: base.footer,
                elements: const [
                  CmsPageComponent(
                    id: 'product_grid',
                    type: 'product_grid',
                    enabled: true,
                    settings: {'products_per_page': 13},
                  ),
                  CmsPageComponent(
                    id: 'filter_bar',
                    type: 'filter_bar',
                    enabled: false,
                    settings: {},
                  ),
                ],
              );
            }),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open search'));
      await tester.pumpAndSettle();
      final field = find.byKey(const Key('catalog-search-overlay-field'));
      await tester.enterText(field, 'unfinished text');
      // Submitting before the suggestion delay must cancel the pending read.
      await tester.pump(const Duration(milliseconds: 180));
      expect(catalog.productQueries, isEmpty);
      await tester.enterText(field, '  shoes & bags  ');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(startedAfterBuild, [false]);
      expect(catalog.productQueries.single.search, 'shoes & bags');
      expect(catalog.productQueries.single.perPage, 13);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(startedAfterBuild, [false, true]);
      expect(catalog.productQueries.last.search, 'shoes & bags');
      expect(find.text('No products match your selection'), findsOneWidget);
    },
  );
}
