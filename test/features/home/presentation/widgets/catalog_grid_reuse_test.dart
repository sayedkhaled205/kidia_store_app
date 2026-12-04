import 'package:flutter/material.dart';
import '../../../../support/catalog_grid_pixels.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_grid.dart';
import 'package:mobishop_store_app/features/home/data/models/home_block_model.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_frame.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/shared/widgets/product/shared_product_card_provider.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card_data.dart';

const settings = <String, dynamic>{
  'columns': 2,
  'gap': 9,
  'card_radius': 19,
  'image_ratio': '1:1',
  'show_rating': false,
  'show_wishlist': false,
  'show_cart': false,
  'show_name': true,
  'name_font_size': 17,
  'name_max_lines': 3,
  'top_spacing': 14,
  'margin_top': 2,
  'margin_bottom': 3,
  'space_up': 5,
  'space_down': 6,
  'padding_vertical': 7,
  'padding_horizontal': 8,
  'background_color': '#EEDDCC',
};
ProductGridBlock gridBlock({String layout = 'grid', bool scoped = true}) =>
    HomeBlockModel.fromJson({
          'id': 'section',
          'type': 'product_grid',
          'enabled': true,
          'data': {
            'layout': layout, 'item_width': 170, 'limit': 6,
            // Duplicated legacy presentation must not add a second frame inset.
            'presentation': {
              'padding_horizontal': 8,
              'padding_vertical': 7,
              'space_up': 5,
              'space_down': 6,
              'margin_top': 2,
              'margin_bottom': 3,
              'background_color': '#EEDDCC',
            },
            if (scoped) 'catalog_settings': settings,
            'items': [
              for (var i = 1; i <= 4; i++)
                {
                  'id': i,
                  'name': i == 1
                      ? 'Product with a long name wrapping over several lines'
                      : 'Item $i',
                  'price': '25',
                  'currency_code': 'USD',
                  'currency_symbol': r'$',
                  'image_url': '',
                  'action': {'type': 'product', 'value': '$i'},
                },
            ],
          },
        })
        as ProductGridBlock;

Widget shell(Widget body, TextDirection direction) => ProviderScope(
  overrides: [
    sharedProductCardProvider.overrideWithValue(
      const CmsPageComponent(
        id: 'global',
        type: 'product_grid',
        enabled: true,
        settings: {
          'columns': 4,
          'gap': 30,
          'name_font_size': 30,
          'card_radius': 0,
        },
      ),
    ),
  ],
  child: MaterialApp(
    home: Directionality(
      textDirection: direction,
      child: Scaffold(
        body: RepaintBoundary(
          key: const Key('catalog-pixel-surface'),
          child: SizedBox.expand(child: body),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'shared grid retains existing Home outer frame without doubling Catalog spacing',
    (tester) async {
      final block = HomeBlockModel.fromJson({
        'id': 'framed',
        'type': 'product_grid',
        'enabled': true,
        'data': {
          'catalog_settings': settings,
          'items': <dynamic>[],
          'presentation': {
            'margin_horizontal': 13,
            'background_color': '#123456',
            'padding_horizontal': 8,
            'space_up': 5,
          },
        },
      });
      await tester.pumpWidget(
        shell(
          HomeBlockFrame(
            block: block,
            child: const SizedBox(width: 40, height: 40),
          ),
          TextDirection.ltr,
        ),
      );
      final frame = tester.widget<Padding>(
        find.byKey(const Key('home-block-frame-framed')),
      );
      expect(frame.padding, const EdgeInsets.symmetric(horizontal: 13));
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox && widget.color == const Color(0xff123456),
        ),
        findsOneWidget,
      );
      final paddings = tester.widgetList<Padding>(
        find.descendant(
          of: find.byType(HomeBlockFrame),
          matching: find.byType(Padding),
        ),
      );
      expect(paddings.where((p) => p.padding == EdgeInsets.zero).length, 1);
    },
  );
  testWidgets(
    'horizontal Catalog renderer mounts a bounded window of 500 products',
    (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final scroll = ScrollController();
      await tester.pumpWidget(
        shell(
          SingleChildScrollView(
            child: CatalogProductGrid(
              sliver: false,
              horizontal: true,
              scrollController: scroll,
              itemWidth: 170,
              items: [
                for (var i = 1; i <= 500; i++)
                  StoreProductCardData(
                    id: i,
                    name:
                        'Product $i with a name that wraps over multiple lines',
                    images: const [],
                    currentPrice: '25',
                    regularPrice: '30',
                    isDiscounted: true,
                    isInStock: true,
                    isOnSale: true,
                    averageRating: 4.5,
                    reviewCount: 10,
                  ),
              ],
              settings: const CmsPageComponent(
                id: 'row',
                type: 'product_grid',
                enabled: true,
                settings: settings,
              ),
              onTap: (_) => null,
            ),
          ),
          TextDirection.ltr,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(StoreProductCard).evaluate().length,
        lessThanOrEqualTo(10),
      );
      expect(find.byKey(const ValueKey<int>(500)), findsNothing);
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(
        find.byType(StoreProductCard).evaluate().length,
        lessThanOrEqualTo(10),
      );
      expect(find.byKey(const ValueKey<int>(1)), findsNothing);
      expect(find.byKey(const ValueKey<int>(500)), findsOneWidget);
      final viewport = tester.getSize(find.byType(ListView));
      final tallest = tester
          .widgetList<StoreProductCard>(find.byType(StoreProductCard))
          .map((card) => tester.getSize(find.byKey(card.key!)).height)
          .reduce((a, b) => a > b ? a : b);
      expect(viewport.height, tallest);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    },
  );
  test('a malformed scoped map cannot silently use legacy styling', () {
    expect(
      () => HomeBlockModel.fromJson({
        'id': 'broken',
        'type': 'product_grid',
        'enabled': true,
        'data': {'catalog_settings': 'invalid', 'items': <dynamic>[]},
      }),
      throwsFormatException,
    );
  });
  for (final width in [320.0, 390.0, 430.0]) {
    for (final direction in TextDirection.values) {
      testWidgets(
        'Catalog and Home share exact card geometry $width $direction',
        (tester) async {
          tester.view.physicalSize = Size(width, 1400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final b = gridBlock();
          await tester.pumpWidget(
            shell(
              CustomScrollView(
                slivers: [
                  CatalogProductGrid(
                    items: b.items.map(StoreProductCardData.home).toList(),
                    settings: const CmsPageComponent(
                      id: 'catalog',
                      type: 'product_grid',
                      enabled: true,
                      settings: settings,
                    ),
                    onTap: (_) => null,
                  ),
                ],
              ),
              direction,
            ),
          );
          await tester.pumpAndSettle();
          final expected = [
            for (var id = 1; id <= 4; id++)
              tester.getRect(find.byKey(ValueKey<int>(id))),
          ];
          final expectedPixels = await catalogGridPixels(
            tester,
            find.byKey(const Key('catalog-pixel-surface')),
            'catalog-$width-${direction.name}',
          );
          final actions = <HomeAction>[];
          await tester.pumpWidget(
            shell(
              SingleChildScrollView(
                child: HomeBlockFrame(
                  block: b,
                  child: ProductGridBlockWidget(
                    block: b,
                    onAction: actions.add,
                  ),
                ),
              ),
              direction,
            ),
          );
          await tester.pumpAndSettle();
          final homePixels = await catalogGridPixels(
            tester,
            find.byKey(const Key('catalog-pixel-surface')),
            'home-$width-${direction.name}',
          );
          expectSameCatalogPixels(expectedPixels, homePixels);
          expect(find.byType(CatalogProductGrid), findsOneWidget);
          expect(find.byType(GridView), findsNothing);
          for (var id = 1; id <= 4; id++) {
            final card = tester.widget<StoreProductCard>(
              find.byKey(ValueKey<int>(id)),
            );
            expect(card.settings!.settings, settings);
            expect(
              tester.getRect(find.byKey(ValueKey<int>(id))),
              expected[id - 1],
            );
          }
          await tester.tap(find.byKey(const ValueKey<int>(1)));
          expect(actions.single.value, '1');
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets('horizontal option uses same shared cards with natural height', (
    tester,
  ) async {
    final b = gridBlock(layout: 'carousel');
    await tester.pumpWidget(
      shell(
        SingleChildScrollView(
          child: HomeBlockFrame(
            block: b,
            child: ProductGridBlockWidget(block: b, onAction: (_) {}),
          ),
        ),
        TextDirection.ltr,
      ),
    );
    await tester.pumpAndSettle();
    final shared = tester.widget<CatalogProductGrid>(
      find.byType(CatalogProductGrid),
    );
    expect(shared.horizontal, isTrue);
    expect(find.byType(ProductCarouselBlockWidget), findsNothing);
    for (var id = 1; id <= 4; id++) {
      expect(tester.getSize(find.byKey(ValueKey<int>(id))).width, 170);
    }
    expect(tester.takeException(), isNull);
  });
  test(
    'catalog settings are immutable and absent map remains a legacy block',
    () {
      final b = gridBlock();
      expect(b.catalogSettings, settings);
      expect(b.productLimit, 6);
      expect(() => b.catalogSettings!['gap'] = 99, throwsUnsupportedError);
      expect(gridBlock(scoped: false).catalogSettings, isNull);
    },
  );
}
