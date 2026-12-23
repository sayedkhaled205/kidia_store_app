import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/core/app_design/app_ui_controls.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/search/presentation/catalog_search_launcher.dart';
import 'package:mobishop_store_app/features/search/presentation/search_screen.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';

import '../../wishlist/support/wishlist_test_data.dart';

CatalogProduct _product(int id, {bool photo = false}) => CatalogProduct(
  id: id,
  name: 'Jacket $id',
  slug: 'jacket-$id',
  type: 'simple',
  prices: const CatalogMoney(
    currencyCode: 'EGP',
    currencyMinorUnit: 2,
    priceMinor: '9900',
  ),
  images: photo
      ? [
          CatalogImage(
            source: Uri.parse('https://img.invalid/$id.jpg'),
            thumbnail: Uri.parse('https://img.invalid/thumb-$id.jpg'),
          ),
        ]
      : [],
);

final _field = find.byType(TextField);
final _list = find.byKey(const Key('product-suggestions'));
final _first = find.byKey(const Key('suggested-product-1'));

Future<void> _open(
  WidgetTester t,
  FakeWishlistCatalogRepository repo, {
  bool inline = false,
  bool arabic = false,
  Map<String, dynamic> controls = const {},
}) async {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => inline
            ? const SearchScreen()
            : Scaffold(
                body: TextButton(
                  onPressed: () => showCatalogSearch(context),
                  child: const Text('Open'),
                ),
              ),
      ),
      GoRoute(
        path: '/search',
        builder: (_, state) =>
            Scaffold(body: Text('Search: ${state.uri.queryParameters['q']}')),
      ),
      GoRoute(
        path: '/product/:id',
        builder: (_, state) =>
            Scaffold(body: Text('Details ${state.pathParameters['id']}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        catalogRepositoryProvider.overrideWithValue(repo),
        cartBadgeCountProvider.overrideWithValue(0),
        cmsPageLayoutProvider.overrideWith(
          (ref, page) => CmsPageLayout.fallback(page),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (_, child) => AppUiControlsScope(
          controls: AppUiControls.fromJson(controls),
          child: child!,
        ),
        locale: Locale(arabic ? 'ar' : 'en'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
      ),
    ),
  );
  await t.pumpAndSettle();
  if (!inline) {
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
  }
}

Future<void> _type(WidgetTester t, String text) async {
  await t.enterText(_field, text);
  await t.pump(const Duration(milliseconds: 310));
  await t.pump();
  await t.pump();
}

void main() {
  for (final arabic in [false, true]) {
    testWidgets(
      'Inline partial Arabic search survives a real drag (ar=$arabic)',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(390, 800);
        addTearDown(t.view.reset);
        final repo = FakeWishlistCatalogRepository(
          onGetProducts: (q) async =>
              catalogPage([for (var i = 1; i <= 6; i++) _product(i)]),
        );
        await _open(t, repo, inline: true, arabic: arabic);
        await _type(t, 'دفا');
        t.view.viewInsets = const FakeViewPadding(bottom: 315);
        await t.pumpAndSettle();
        expect(_list, findsOneWidget);
        final last = find.byKey(const Key('suggested-product-6'));
        expect(last.hitTestable(), findsNothing);
        await t.drag(_list, const Offset(0, -360));
        await t.pumpAndSettle();
        expect(_list, findsOneWidget);
        expect(
          t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
          isTrue,
        );
        expect(t.widget<TextField>(_field).controller!.text, 'دفا');
        expect(repo.productQueries.single.search, 'دفا');
        expect(last.hitTestable(), findsOneWidget);
        await t.tap(last);
        await t.pumpAndSettle();
        expect(find.text('Details 6'), findsOneWidget);
        expect(_list, findsNothing);
      },
    );
  }

  for (final inline in [false, true]) {
    testWidgets(
      'Disabled suggestions skip reads, keep submit (inline $inline)',
      (t) async {
        final repo = FakeWishlistCatalogRepository(
          onGetProducts: (_) async => catalogPage([_product(1)]),
        );
        await _open(
          t,
          repo,
          inline: inline,
          controls: {'search_suggestions_enabled': false},
        );
        await _type(t, 'pants');
        expect(repo.productQueries, isEmpty);
        expect(_list, findsNothing);
        await t.testTextInput.receiveAction(TextInputAction.search);
        await t.pumpAndSettle();
        expect(_list, findsNothing);
        if (!inline) expect(find.text('Search: pants'), findsOneWidget);
        expect(repo.productQueries.where((q) => q.homeCardsOnly), isEmpty);
      },
    );
  }
  testWidgets('Two suggestions and Arabic See more navigate to full results', (
    t,
  ) async {
    final repo = FakeWishlistCatalogRepository(
      onGetProducts: (_) async =>
          catalogPage([_product(1), _product(2), _product(3)]),
    );
    await _open(
      t,
      repo,
      arabic: true,
      controls: {'search_suggestions_limit': '2'},
    );
    await _type(t, 'جاكيت');
    expect(repo.productQueries.single.perPage, 2);
    expect(find.text('Jacket 3'), findsNothing);
    await t.tap(find.text('عرض المزيد'));
    await t.pumpAndSettle();
    expect(find.text('Search: جاكيت'), findsOneWidget);
    expect(_list, findsNothing);
  });
  testWidgets(
    'A short page can advance and a page error still allows full search',
    (t) async {
      final repo = FakeWishlistCatalogRepository(
        onGetProducts: (q) async {
          if (q.page > 1) throw StateError('offline');
          return CatalogPage(
            items: [_product(1), _product(1)],
            page: q.page,
            perPage: q.perPage,
            totalItems: 20,
            totalPages: 2,
          );
        },
      );
      await _open(t, repo, controls: {'search_suggestions_limit': 'all'});
      await _type(t, 'winter');
      await t.pumpAndSettle();
      expect(repo.productQueries.map((q) => q.page), [1, 2]);
      await t.tap(find.byKey(const Key('search-suggestions-see-more')));
      await t.pumpAndSettle();
      expect(find.text('Search: winter'), findsOneWidget);
    },
  );

  for (final count in ['20', '30', '40', '50', 'all']) {
    testWidgets('Lazy $count suggestions with hidden See more', (t) async {
      final repo = FakeWishlistCatalogRepository(
        onGetProducts: (q) async => CatalogPage(
          items: [
            for (var i = 1; i <= 10; i++) _product((q.page - 1) * 10 + i),
          ],
          page: q.page,
          perPage: q.perPage,
          totalItems: 60,
          totalPages: 6,
        ),
      );
      await _open(
        t,
        repo,
        inline: true,
        controls: {
          'search_suggestions_limit': count,
          'search_suggestions_see_more': false,
        },
      );
      await _type(t, 'summer');
      expect(repo.productQueries.single.perPage, 10);
      final pages = count == 'all' ? 6 : int.parse(count) ~/ 10;
      final list = t.widget<ListView>(
        find.descendant(of: _list, matching: find.byType(ListView)),
      );
      final scroll = list.controller!;
      for (var i = 0; i <= pages; i++) {
        scroll.jumpTo(scroll.position.maxScrollExtent);
        await t.pumpAndSettle();
      }
      expect(
        repo.productQueries.map((q) => q.page),
        List.generate(pages, (i) => i + 1),
      );
      expect(find.text('Jacket ${pages * 10}'), findsOneWidget);
      expect(
        find.byKey(const Key('search-suggestions-see-more')),
        findsNothing,
      );
    });
  }

  for (final inline in [false, true]) {
    testWidgets(
      'Debounced product-only matches open details from ${inline ? 'results' : 'top dialog'}',
      (t) async {
        final repo = FakeWishlistCatalogRepository(
          onGetProducts: (query) async =>
              catalogPage([_product(1), _product(1), _product(2)]),
        );
        await _open(t, repo, inline: inline);
        await _type(t, 'ج');
        expect(repo.productQueries, isEmpty);
        await t.enterText(_field, 'جا');
        await t.pump(const Duration(milliseconds: 220));
        await _type(t, ' جاكيت ');
        final query = repo.productQueries.single;
        expect(query.search, 'جاكيت');
        expect(query.homeCardsOnly, isTrue);
        expect(query.perPage, 6);
        expect(_first, findsOneWidget);
        expect(
          find.descendant(of: _list, matching: find.byType(AppNetworkImage)),
          findsNWidgets(2),
        );
        expect(
          t.getTopLeft(_list).dy,
          greaterThan(t.getBottomRight(_field).dy),
        );
        await t.tap(_first);
        await t.pumpAndSettle();
        expect(find.text('Details 1'), findsOneWidget);
        expect(_list, findsNothing);
        expect(repo.productQueries, hasLength(1));
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(_list, findsNothing);
      },
    );
  }

  testWidgets(
    'Stale matches cannot replace newer ones. Submit keeps full search.',
    (t) async {
      final first = Completer<CatalogPage<CatalogProduct>>();
      final repo = FakeWishlistCatalogRepository(
        onGetProducts: (q) async =>
            q.search == 'old' ? first.future : catalogPage([_product(2)]),
      );
      await _open(t, repo);
      await _type(t, 'old');
      await _type(t, 'red & blue');
      first.complete(catalogPage([_product(1)]));
      await t.pumpAndSettle();
      expect(_first, findsNothing);
      expect(find.text('Jacket 2'), findsOneWidget);
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      expect(_list, findsNothing);
      expect(find.text('Search: red & blue'), findsOneWidget);
    },
  );

  testWidgets(
    'Arabic menu stays above keyboard, uses thumbnails and closes on clear',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 600);
      addTearDown(t.view.reset);
      final repo = FakeWishlistCatalogRepository(
        onGetProducts: (q) async => catalogPage([
          _product(1, photo: true),
          for (var i = 2; i <= 6; i++) _product(i),
        ]),
      );
      await _open(t, repo, arabic: true);
      await _type(t, 'جاكيت');
      expect(
        t
            .widget<AppNetworkImage>(
              find.descendant(
                of: _first,
                matching: find.byType(AppNetworkImage),
              ),
            )
            .imageUrl,
        'https://img.invalid/thumb-1.jpg',
      );
      expect(
        t
            .getCenter(
              find.descendant(
                of: _first,
                matching: find.byType(AppNetworkImage),
              ),
            )
            .dx,
        greaterThan(t.getCenter(_first).dx),
      );
      t.view.viewInsets = const FakeViewPadding(bottom: 310);
      await t.pump();
      await t.pump();
      expect(t.getBottomRight(_list).dy, lessThanOrEqualTo(290));
      await t.drag(_list, const Offset(0, -310));
      await t.pump();
      expect(
        find.byKey(const Key('suggested-product-6')).hitTestable(),
        findsOneWidget,
      );
      await t.enterText(_field, '');
      await t.pump();
      expect(_list, findsNothing);
      expect(repo.productQueries, hasLength(1));
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Empty and failed searches keep typing available, and clearing removes matches',
    (t) async {
      final repo = FakeWishlistCatalogRepository(
        onGetProducts: (q) async {
          if (q.search == 'offline') throw StateError('offline');
          if (q.search == 'none') return catalogPage([]);
          return catalogPage([_product(1)]);
        },
      );
      await _open(t, repo, inline: true);
      await _type(t, 'none');
      expect(
        find.descendant(
          of: _list,
          matching: find.text('No products match your selection'),
        ),
        findsOneWidget,
      );
      await _type(t, 'offline');
      expect(
        find.descendant(
          of: _list,
          matching: find.text('The store could not load this catalog data.'),
        ),
        findsOneWidget,
      );
      await _type(t, 'again');
      expect(_first, findsOneWidget);
      await t.tap(find.byIcon(Icons.close_rounded).first);
      await t.pumpAndSettle();
      expect(_list, findsNothing);
      expect(repo.productQueries, hasLength(3));
    },
  );
}
