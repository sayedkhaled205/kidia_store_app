import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_ui_controls.dart';
import 'package:mobishop_store_app/features/cart/presentation/adapters/product_purchase_selection.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_variation.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/product/presentation/widgets/product_quick_add.dart';
import 'package:mobishop_store_app/features/product/presentation/widgets/unavailable_product_option.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';

import '../support/product_test_data.dart';

void main() {
  testWidgets(
    'button-only quick add follows edits without losing the selection',
    (tester) async {
      final edits = ValueNotifier(AppUiControls.defaults);
      addTearDown(edits.dispose);
      await tester.pumpWidget(
        ValueListenableBuilder(
          valueListenable: edits,
          child: _configuredApp(simpleProduct),
          builder: (_, controls, child) =>
              AppUiControlsScope(controls: controls, child: child!),
        ),
      );
      await _openQuickAdd(tester, simpleProduct.id);
      final submit = find.byKey(const Key('product-quick-add-submit'));
      final original = tester.getRect(submit);
      expect(original.height, 54);
      await tester.tap(find.byKey(const Key('quantity-increment')));
      await tester.pumpAndSettle();
      edits.value = AppUiControls.fromJson({
        'quickadd_side_padding': 8,
        'quickadd_vertical_padding': 6,
        'quickadd_button_height': 66,
        'quickadd_button_radius': 12,
        'quickadd_button_font_size': 18,
      });
      await tester.pumpAndSettle();
      final updated = tester.getRect(submit);
      expect(updated.height, 66);
      expect(updated.width, original.width + 24);
      expect(updated.bottom, original.bottom + 10);
      final style = tester.widget<FilledButton>(submit).style!;
      expect(style.textStyle!.resolve({})?.fontSize, 18);
      final shape = style.shape!.resolve({}) as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(12));
      edits.value = AppUiControls.defaults;
      await tester.pumpAndSettle();
      expect(tester.getRect(submit), original);
      expect(find.text('2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final ar in [false, true]) {
    testWidgets('quick add uses localized headings and price ar=$ar', (
      tester,
    ) async {
      const item = CatalogProduct(
        id: 42,
        slug: 'shirt',
        name: 'Shirt',
        type: 'variable',
        isInStock: true,
        isPurchasable: true,
        prices: CatalogMoney(
          currencyCode: 'EGP',
          currencyMinorUnit: 2,
          priceMinor: '25050',
        ),
        attributes: [sizeAttribute, colorAttribute],
        variations: testVariations,
      );
      await tester.pumpWidget(
        _configuredApp(item, locale: Locale(ar ? 'ar' : 'en')),
      );
      await _openQuickAdd(tester, item.id);
      final price = find.text(ar ? '250.50 ج.م' : 'EGP 250.50');
      final size = find.text(ar ? 'المقاس' : 'Size');
      expect(find.text(ar ? 'اللون' : 'Color'), findsOneWidget);
      expect(
        tester.widget<Text>(price).style?.color,
        tester.widget<Text>(size).style?.color,
      );
    });
  }

  testWidgets('quick add uses the compact photo with original fallback', (
    tester,
  ) async {
    final image = CatalogImage(
      source: Uri.parse('https://example.test/full.jpg'),
      compactVariant: Uri.parse('https://example.test/compact.jpg'),
    );
    final product = CatalogProduct(
      id: simpleProduct.id,
      name: simpleProduct.name,
      type: simpleProduct.type,
      slug: simpleProduct.slug,
      prices: simpleProduct.prices,
      isPurchasable: true,
      isInStock: true,
      images: [image],
    );
    await tester.pumpWidget(_configuredApp(product));
    await tester.tap(find.byKey(Key('quick-add-product-${product.id}')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    final photo = find
        .descendant(
          of: find.byKey(const Key('product-quick-add-sheet')),
          matching: find.byType(AppNetworkImage),
        )
        .first;
    final displayed = tester.widget<AppNetworkImage>(photo);
    expect(displayed.imageUrl, image.compactVariant.toString());
    expect(displayed.decodeAtDisplaySize, isTrue);
    expect(tester.getSize(photo), const Size(150, 190));
    final fallback = displayed.errorWidget as AppNetworkImage;
    expect(fallback.imageUrl, image.source.toString());
    expect(fallback.decodeAtDisplaySize, isTrue);
    await tester.tap(find.byKey(const Key('quick-add-image-0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    final full = find.byKey(const Key('fullscreen-product-image-0'));
    expect(
      tester.widget<AppNetworkImage>(full).imageUrl,
      image.source.toString(),
    );
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.byKey(const Key('product-quick-add-sheet')), findsOneWidget);
  });

  testWidgets('quick add is visible by default on a product card', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('quick-add-product-42')), findsOneWidget);
    final Finder shell = find.byKey(const Key('quick-add-shell-42'));
    expect(tester.getSize(shell), const Size.square(40));
    expect(find.byIcon(Icons.add_rounded), findsOneWidget);
  });

  testWidgets('owning product element can disable quick add', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app(enabled: false));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('quick-add-product-42')), findsNothing);
  });

  testWidgets('quick add background accepts a compact size below twenty', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app(backgroundSize: 12));
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.byKey(const Key('quick-add-shell-42'))),
      const Size.square(12),
    );
  });
  testWidgets('quick add sends the chosen simple product quantity', (
    tester,
  ) async {
    ProductPurchaseSelection? submitted;
    await tester.pumpWidget(
      _configuredApp(
        simpleProduct,
        onAdd: (selection) => submitted = selection,
      ),
    );
    await _openQuickAdd(tester, simpleProduct.id);

    await tester.tap(find.byKey(const Key('quantity-increment')));
    await tester.pump();
    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.byKey(const Key('product-quick-add-submit')));
    await tester.pumpAndSettle();

    expect(submitted?.productId, simpleProduct.id);
    expect(submitted?.quantity, 2);
    expect(find.byKey(const Key('product-quick-add-sheet')), findsOneWidget);
    expect(find.text('Added to cart'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Added to cart'), findsNothing);
    expect(find.text('Add to cart'), findsOneWidget);
    await tester.tap(find.byKey(const Key('product-quick-add-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product-quick-add-sheet')), findsNothing);
  });

  testWidgets(
    'quick add keeps the sheet open and resets the stock timer on retry',
    (tester) async {
      int writes = 0;
      await tester.pumpWidget(
        _configuredApp(
          simpleProduct,
          onAdd: (_) => writes++,
          result: const CartActionResult.failure(
            'Not enough stock for &quot;Strawberry 8Y&quot;',
            isStockError: true,
          ),
        ),
      );
      await _openQuickAdd(tester, simpleProduct.id);
      final submit = find.byKey(const Key('product-quick-add-submit'));
      final warning = find.byKey(const Key('add-to-cart-error'));
      await tester.tap(submit);
      await tester.pump();
      expect(warning, findsOneWidget);
      expect(find.textContaining('&quot;'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(submit);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2999));
      expect(warning, findsOneWidget);
      expect(writes, 2);
      await tester.pump(const Duration(milliseconds: 1));
      expect(warning, findsNothing);
      expect(submit, findsOneWidget);
      expect(find.byKey(const Key('quick-add-confirmation')), findsNothing);
    },
  );

  testWidgets(
    'photo variants use matching squares in quick add without a chart',
    (tester) async {
      await tester.pumpWidget(
        _configuredApp(
          variableProduct,
          variations: [
            for (final variation in testVariations)
              CatalogVariation(
                id: variation.id,
                attributes: variation.attributes,
                isInStock: variation.isInStock,
                image: CatalogImage(
                  source: Uri.parse('https://example.com/red.jpg'),
                ),
              ),
          ],
        ),
      );
      await _openQuickAdd(tester, variableProduct.id);
      final color = find.byKey(const Key('product-option-pa_color-red'));
      final size = find.byKey(const Key('product-option-pa_size-s'));
      expect(tester.getSize(color), const Size.square(52));
      expect(tester.getSize(size), tester.getSize(color));
      await tester.tap(color);
      await tester.pumpAndSettle();
      await tester.tap(size);
      await tester.pumpAndSettle();
      expect(tester.getSize(size), tester.getSize(color));
      expect(tester.takeException(), isNull);
    },
  );

  for (final visible in [true, false]) {
    testWidgets(
      'quick add uses builder availability settings (visible: $visible)',
      (tester) async {
        await tester.pumpWidget(
          _configuredApp(
            variableProduct,
            showAvailability: visible,
            availabilityColor: '#427b9D',
            variations: [
              for (final variation in testVariations)
                CatalogVariation(
                  id: variation.id,
                  attributes: variation.attributes,
                  isInStock: variation.isInStock,
                  maxPurchaseQuantity: 10,
                ),
            ],
          ),
        );
        await _openQuickAdd(tester, variableProduct.id);
        await tester.tap(find.text('Red'));
        await tester.pump();
        await tester.tap(find.text('Small'));
        await tester.pump();
        final notice = find.byKey(
          const Key('selected-variation-available-quantity'),
        );
        expect(notice, visible ? findsOneWidget : findsNothing);
        if (visible) {
          expect(
            tester.widget<Text>(notice).style?.color,
            const Color(0xFF427B9D),
          );
          expect(tester.widget<Text>(notice).data, 'Available to order: 10');
        }
      },
    );
  }

  testWidgets(
    'variant quantity follows options and respects variation limits',
    (tester) async {
      ProductPurchaseSelection? submitted;
      await tester.pumpWidget(
        _configuredApp(
          variableProduct,
          variations: [
            for (final variation in testVariations)
              CatalogVariation(
                id: variation.id,
                attributes: variation.attributes,
                isInStock: variation.isInStock,
                soldIndividually: variation.id == 101,
                maxPurchaseQuantity: variation.id == 103 ? 2 : null,
              ),
          ],
          onAdd: (selection) => submitted = selection,
        ),
      );
      await _openQuickAdd(tester, variableProduct.id);

      final increment = find.byKey(const Key('quantity-increment'));
      final quantity = find.byKey(const Key('product-quantity'));
      final availability = find.byKey(
        const Key('selected-variation-available-quantity'),
      );
      expect(
        tester.getTopLeft(quantity).dy,
        greaterThan(tester.getBottomLeft(find.text('Medium')).dy),
      );
      expect(tester.widget<IconButton>(increment).onPressed, isNull);
      expect(availability, findsNothing);

      await tester.tap(find.text('Red'));
      await tester.pump();
      final small = find.widgetWithText(ChoiceChip, 'Small');
      final medium = find.widgetWithText(ChoiceChip, 'Medium');
      final unavailableStyle = find.byType(UnavailableProductOption);
      final disabledMedium = find.ancestor(
        of: medium,
        matching: unavailableStyle,
      );
      final slash = find.descendant(
        of: disabledMedium,
        matching: find.byWidgetPredicate(
          (widget) => widget is CustomPaint && widget.child is ChoiceChip,
        ),
      );
      final slashBounds = tester.getRect(slash);
      final chipBounds = tester.getRect(
        find.descendant(of: medium, matching: find.byType(Material)),
      );
      final canvas = TestRecordingCanvas();
      tester
          .widget<CustomPaint>(slash)
          .foregroundPainter!
          .paint(canvas, slashBounds.size);
      final line = canvas.invocations.singleWhere(
        (record) => record.invocation.memberName == #drawLine,
      );
      for (final point in line.invocation.positionalArguments.take(2)) {
        expect(
          chipBounds.contains(slashBounds.topLeft + (point as Offset)),
          true,
        );
      }
      expect(tester.widget<ChoiceChip>(medium).onSelected, isNull);
      expect(
        find.ancestor(of: small, matching: unavailableStyle),
        findsNothing,
      );
      await tester.tap(find.text('Small'));
      await tester.pump();
      expect(tester.widget<IconButton>(increment).onPressed, isNull);
      expect(tester.widget<Text>(quantity).data, '1');
      expect(tester.widget<Text>(availability).data, 'Available to order: 1');

      await tester.tap(find.text('Blue'));
      await tester.pump();
      expect(availability, findsNothing);
      expect(
        find.ancestor(of: medium, matching: unavailableStyle),
        findsNothing,
      );
      await tester.tap(find.text('Medium'));
      await tester.pump();
      expect(tester.widget<Text>(availability).data, 'Available to order: 2');
      expect(
        tester.getTopLeft(availability).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(medium).dy),
      );
      expect(
        tester.getBottomLeft(availability).dy,
        lessThanOrEqualTo(tester.getTopLeft(quantity).dy),
      );
      await tester.tap(increment);
      await tester.pump();

      expect(tester.widget<Text>(quantity).data, '2');
      expect(tester.widget<IconButton>(increment).onPressed, isNull);
      await tester.tap(find.byKey(const Key('product-quick-add-submit')));
      await tester.pumpAndSettle();

      expect(submitted?.productId, 103);
      expect(submitted?.catalogProductId, variableProduct.id);
      expect(submitted?.quantity, 2);
    },
  );

  testWidgets('quick add marks sold-out colors with the stepper hidden', (
    tester,
  ) async {
    await tester.pumpWidget(
      _configuredApp(
        variableProduct,
        showQuantity: false,
        variations: [
          for (final variation in testVariations)
            CatalogVariation(
              id: variation.id,
              attributes: variation.attributes,
              isInStock: variation.id == 103,
              maxPurchaseQuantity: variation.id == 103 ? 2 : null,
            ),
        ],
      ),
    );
    await _openQuickAdd(tester, variableProduct.id);
    final red = find.widgetWithText(ChoiceChip, 'Red');
    final blue = find.widgetWithText(ChoiceChip, 'Blue');
    final unavailableStyle = find.byType(UnavailableProductOption);
    expect(tester.widget<ChoiceChip>(red).onSelected, isNull);
    expect(find.ancestor(of: red, matching: unavailableStyle), findsOneWidget);
    expect(find.ancestor(of: blue, matching: unavailableStyle), findsNothing);

    await tester.tap(blue);
    await tester.pump();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Medium'));
    await tester.pump();
    expect(find.text('Available to order: 2'), findsOneWidget);
    expect(find.byKey(const Key('product-quantity')), findsNothing);
  });

  for (final variationsEnabled in [true, false]) {
    testWidgets(
      'quick add hides quantity when disallowed ($variationsEnabled)',
      (tester) async {
        await tester.pumpWidget(
          _configuredApp(
            simpleProduct,
            variationsEnabled: variationsEnabled,
            showQuantity: !variationsEnabled,
          ),
        );
        await _openQuickAdd(tester, simpleProduct.id);

        expect(find.byKey(const Key('product-quantity')), findsNothing);
        expect(
          find.byKey(const Key('product-quick-add-submit')),
          findsOneWidget,
        );
      },
    );
  }
}

Future<void> _openQuickAdd(WidgetTester tester, int productId) async {
  await tester.tap(find.byKey(Key('quick-add-product-$productId')));
  await tester.pumpAndSettle();
}

Widget _configuredApp(
  CatalogProduct product, {
  List<CatalogVariation> variations = const [],
  Locale? locale,
  bool showQuantity = true,
  bool showAvailability = true,
  String availabilityColor = '',
  bool variationsEnabled = true,
  ValueChanged<ProductPurchaseSelection>? onAdd,
  CartActionResult result = const CartActionResult.success(),
}) {
  final layout = CmsPageLayout.fallback('product');
  return ProviderScope(
    overrides: [
      catalogRepositoryProvider.overrideWithValue(
        ProductFakeCatalogRepository(product: product, variations: variations),
      ),
      cmsPageLayoutProvider('product').overrideWithValue(
        AsyncData(
          CmsPageLayout(
            page: layout.page,
            header: layout.header,
            footer: layout.footer,
            elements: [
              CmsPageComponent(
                id: 'variations',
                type: 'variations',
                enabled: variationsEnabled,
                settings: {
                  'show_quantity': showQuantity,
                  'show_available_quantity': showAvailability,
                  'available_quantity_color': availabilityColor,
                },
              ),
            ],
          ),
        ),
      ),
      addProductPurchaseSelectionProvider.overrideWithValue((selection) async {
        onAdd?.call(selection);
        return result;
      }),
    ],
    child: _app(productId: product.id, locale: locale),
  );
}

Widget _app({
  Locale? locale,
  bool enabled = true,
  double backgroundSize = 40,
  int productId = 42,
}) {
  return MaterialApp(
    locale: locale,
    supportedLocales: const [Locale('en'), Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Scaffold(
      body: ProductQuickAddButton(
        productId: productId,
        enabled: enabled,
        backgroundSize: backgroundSize,
      ),
    ),
  );
}
