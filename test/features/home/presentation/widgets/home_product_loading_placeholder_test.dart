import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_design_providers58.dart';
import 'package:mobishop_store_app/features/home/data/models/home_block_model.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_renderer.dart';

HomeBlock products({
  bool horizontal = false,
  bool catalog = true,
  int limit = 12,
}) => HomeBlockModel.fromJson({
  'id': 'flash',
  'type': catalog ? 'product_grid' : 'product_carousel',
  'enabled': true,
  'data': {
    'title': 'Flash Sale',
    'items': <dynamic>[],
    'layout': horizontal ? 'carousel' : 'grid',
    'item_width': 160,
    'limit': limit,
    'image_ratio': 1.25,
    'show_name': false,
    'show_price': false,
    if (catalog)
      'catalog_settings': {
        'columns': 3,
        'gap': 8,
        'image_ratio': 1.25,
        'top_spacing': 0,
        'show_name': false,
        'show_price': false,
        'content_top_padding': 0,
        'content_bottom_padding': 0,
      },
  },
});

Widget app(
  HomeBlock block, {
  TextDirection direction = TextDirection.ltr,
  ValueChanged<HomeAction>? onAction,
}) => ProviderScope(
  overrides: [portableAppDesign58Provider.overrideWithValue(null)],
  child: MaterialApp(
    home: Directionality(
      textDirection: direction,
      child: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: 360,
            child: CustomScrollView(
              slivers: [
                HomeBlockRenderer(
                  blocks: [
                    block,
                    const SpacerBlock(id: 'later', enabled: true, height: 20),
                  ],
                  onAction: onAction ?? (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  ),
);

Finder card(int index) =>
    find.byKey(ValueKey('home-product-loading-card-flash-$index'));

void main() {
  testWidgets('pending configured products use one quiet row', (tester) async {
    await tester.pumpWidget(app(CatalogLoadingBlock(products())));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Flash Sale'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('home-product-loading-flash')),
      findsOneWidget,
    );
    expect(card(2), findsOneWidget);
    expect(card(3), findsNothing);
    expect(tester.getSize(card(0)).width, closeTo((360 - 40 - 16) / 3, .01));
    expect(
      tester.getSize(card(0)).height,
      closeTo(tester.getSize(card(0)).width / 1.25, .01),
    );
    expect(tester.getTopLeft(card(2)).dy, tester.getTopLeft(card(0)).dy);
    expect(find.byKey(const Key('home-block-frame-later')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final direction in TextDirection.values) {
    testWidgets(
      'pending carousel uses configured card width and clips the peek $direction',
      (tester) async {
        await tester.pumpWidget(
          app(
            CatalogLoadingBlock(products(horizontal: true, catalog: false)),
            direction: direction,
          ),
        );
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(tester.getSize(card(0)).width, 160);
        expect(tester.getSize(card(0)).height, closeTo(160 / 1.25 + 17, .01));
        expect(card(1), findsOneWidget);
        final firstX = tester.getCenter(card(0)).dx;
        final secondX = tester.getCenter(card(1)).dx;
        expect(
          direction == TextDirection.rtl ? firstX > secondX : firstX < secondX,
          isTrue,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('successful empty and failed sections stay distinct', (
    tester,
  ) async {
    HomeAction? action;
    final original = products();
    await tester.pumpWidget(app(original));
    expect(find.byKey(const Key('home-block-frame-flash')), findsNothing);
    await tester.pumpWidget(
      app(
        CatalogUnavailableBlock(original),
        onAction: (value) => action = value,
      ),
    );
    expect(
      find.byKey(const ValueKey('home-product-loading-flash')),
      findsNothing,
    );
    await tester.tap(find.text('Reload this section'));
    expect(action?.type, 'retry_home');
  });
}
