import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/theme/mobishop_theme.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_pagination_footer.dart';
import 'package:mobishop_store_app/features/home/data/models/home_block_model.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/kids_home_product_feed.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/shared/widgets/product/shared_product_card_provider.dart';

const moreKey = ValueKey('home-products-more-more-grid');
ProductGridBlock block(Map<String, dynamic> settings) =>
    HomeBlockModel.fromJson({
          'id': 'more-grid',
          'type': 'product_grid',
          'enabled': true,
          'data': {
            'title': 'Products title',
            'items': <dynamic>[],
            'show_view_all': true,
            'view_all_action': {'type': 'brand', 'value': '37'},
            ...settings,
          },
        })
        as ProductGridBlock;
Future<void> pump(
  WidgetTester tester,
  ProductGridBlock value, {
  TextDirection direction = TextDirection.ltr,
  String locale = 'en',
  ValueChanged<HomeAction>? onAction,
  Widget? child,
  CatalogRepository? repository,
}) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedProductCardProvider.overrideWithValue(null),
        cmsPageLayoutProvider(
          'catalog',
        ).overrideWith((ref) async => CmsPageLayout.fallback('catalog')),
        if (repository != null)
          catalogRepositoryProvider.overrideWithValue(repository),
      ],
      child: MaterialApp(
        theme: MobiShopTheme.light,
        locale: Locale(locale),
        supportedLocales: const [Locale('en'), Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Directionality(
          textDirection: direction,
          child: Scaffold(
            body: SingleChildScrollView(
              child:
                  child ??
                  ProductGridBlockWidget(
                    block: value,
                    onAction: onAction ?? (_) {},
                  ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class Catalog implements CatalogRepository {
  final queries = <CatalogProductQuery>[];
  @override
  Future<CatalogPage<CatalogProduct>> getProducts(
    CatalogProductQuery query,
  ) async {
    queries.add(query);
    return CatalogPage(
      items: [
        for (final id in (query.page == 1 ? [1, 2] : [3]))
          CatalogProduct(
            id: id,
            name: 'Product $id',
            slug: 'item-$id',
            type: 'simple',
            prices: const CatalogMoney(
              currencyCode: 'EGP',
              currencySymbol: 'EGP',
              currencyMinorUnit: 2,
              priceMinor: '2500',
            ),
            brands: const [
              CatalogCategory(id: 37, name: 'Brand', slug: 'brand'),
            ],
          ),
      ],
      page: query.page,
      perPage: query.perPage,
      totalItems: 3,
      totalPages: 2,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final locale in ['en', 'ar']) {
    testWidgets(
      'old/default More keeps exact footer padding, centered TextButton and theme $locale',
      (tester) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await pump(tester, block({}), locale: locale);
        final more = find.byKey(moreKey);
        final button = tester.widget<TextButton>(more);
        expect(button.style, isNull);
        expect(tester.getCenter(more).dx, closeTo(195, .01));
        expect(
          tester.getTopLeft(more).dy,
          greaterThan(tester.getBottomLeft(find.text('Products title')).dy),
        );
        final paddings = find.ancestor(
          of: more,
          matching: find.byWidgetPredicate(
            (w) =>
                w is Padding &&
                w.padding == const EdgeInsets.fromLTRB(16, 0, 16, 12),
          ),
        );
        expect(paddings, findsOneWidget);
        expect(
          find.text(locale == 'ar' ? 'عرض الكل' : 'View all'),
          findsOneWidget,
        );
        expect(
          DefaultTextStyle.of(
            tester.element(find.text(locale == 'ar' ? 'عرض الكل' : 'View all')),
          ).style.fontSize,
          14,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final style in ['text', 'filled', 'outlined']) {
    for (final shape in ['rectangle', 'rounded', 'pill']) {
      testWidgets(
        'More renders $style / $shape and preserves custom destination',
        (tester) async {
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          HomeAction? action;
          await pump(
            tester,
            block({
              'view_all_position': 'top',
              'view_all_style': style,
              'view_all_shape': shape,
              'view_all_label': 'Custom More',
              'view_all_action': {'type': 'category', 'value': '84'},
            }),
            onAction: (a) => action = a,
          );
          final more = find.byKey(moreKey);
          final button = tester.widget<ButtonStyleButton>(more);
          expect(
            button,
            style == 'filled'
                ? isA<FilledButton>()
                : style == 'outlined'
                ? isA<OutlinedButton>()
                : isA<TextButton>(),
          );
          final resolved = button.style?.shape?.resolve({});
          if (shape == 'pill' && style == 'text') {
            expect(button.style, isNull);
          } else if (shape == 'pill') {
            expect(resolved, isA<StadiumBorder>());
          } else {
            expect(
              (resolved as RoundedRectangleBorder).borderRadius,
              BorderRadius.circular(shape == 'rounded' ? 12 : 0),
            );
          }
          expect(
            tester.getBottomLeft(more).dy,
            lessThanOrEqualTo(
              tester.getTopLeft(find.text('Products title')).dy,
            ),
          );
          await tester.tap(more);
          expect(action?.type, 'category');
          expect(action?.value, '84');
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  for (final direction in TextDirection.values) {
    for (final alignment in ['start', 'center', 'end']) {
      testWidgets('More directional alignment $alignment in $direction', (
        tester,
      ) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await pump(
          tester,
          block({'view_all_alignment': alignment}),
          direction: direction,
        );
        final rect = tester.getRect(find.byKey(moreKey));
        if (alignment == 'center') {
          expect(rect.center.dx, closeTo(195, .01));
        } else if ((alignment == 'start') == (direction == TextDirection.ltr)) {
          expect(rect.left, closeTo(16, .01));
        } else {
          expect(rect.right, closeTo(374, .01));
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
  testWidgets('OFF hides More while retaining every saved appearance value', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final value = block({
      'show_view_all': false,
      'view_all_position': 'top',
      'view_all_alignment': 'end',
      'view_all_style': 'filled',
      'view_all_shape': 'rectangle',
    });
    await pump(tester, value);
    expect(find.byKey(moreKey), findsNothing);
    expect(
      [
        value.viewAllPosition,
        value.viewAllAlignment,
        value.viewAllStyle,
        value.viewAllShape,
      ],
      ['top', 'end', 'filled', 'rectangle'],
    );
  });
  testWidgets('missing More destination remains disabled', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pump(
      tester,
      block({'view_all_action': null, 'view_all_style': 'outlined'}),
    );
    expect(
      tester.widget<OutlinedButton>(find.byKey(moreKey)).onPressed,
      isNull,
    );
  });
  for (final layout in ['grid', 'carousel']) {
    for (final unified in [false, true]) {
      testWidgets(
        'More appearance survives initial/page copies $layout unified=$unified with Brand intact',
        (tester) async {
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final scroll = ScrollController();
          addTearDown(scroll.dispose);
          final catalog = Catalog();
          final value = block({
            'source': 'brand',
            'limit': 'all',
            'layout': layout,
            'catalog_query': {
              'kind': 'products',
              'mode': 'brand',
              'brand_id': 37,
              'limit': 8,
              'sort': 'newest',
            },
            'view_all_position': 'top',
            'view_all_alignment': 'end',
            'view_all_style': 'filled',
            'view_all_shape': 'rounded',
            if (unified)
              'catalog_settings': {
                'products_per_page': 2,
                'pagination_mode': 'load_more',
                'show_cart': false,
                'show_wishlist': false,
              },
          });
          await pump(
            tester,
            value,
            repository: catalog,
            child: SingleChildScrollView(
              controller: scroll,
              child: KidsHomeProductFeed(
                block: value,
                scrollController: scroll,
                onAction: (_) {},
              ),
            ),
          );
          if (unified) {
            tester
                .widget<CatalogPaginationFooter>(
                  find.byType(CatalogPaginationFooter),
                )
                .onLoadMore();
            await tester.pumpAndSettle();
          } else {
            // These two cards fit the viewport. Forward motion on the
            // section still asks for the next page along its own axis.
            await tester.drag(
              find.byType(ProductGridBlockWidget),
              layout == 'carousel'
                  ? const Offset(-260, 0)
                  : const Offset(0, -260),
            );
            await tester.pumpAndSettle();
          }
          final rendered = tester
              .widget<ProductGridBlockWidget>(
                find.byType(ProductGridBlockWidget),
              )
              .block;
          expect(
            [
              rendered.viewAllPosition,
              rendered.viewAllAlignment,
              rendered.viewAllStyle,
              rendered.viewAllShape,
            ],
            ['top', 'end', 'filled', 'rounded'],
          );
          expect(rendered.items.map((p) => p.id), [1, 2, 3]);
          expect(catalog.queries.map((q) => q.page), [1, 2]);
          expect(
            catalog.queries.every(
              (q) => q.brandIds.single == 37 && q.sort == CatalogSort.newest,
            ),
            isTrue,
          );
          expect(tester.widget(find.byKey(moreKey)), isA<FilledButton>());
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
}
