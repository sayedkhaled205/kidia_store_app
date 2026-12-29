import 'package:mobishop_store_app/features/catalog/data/models/catalog_product_model.dart';
import 'package:mobishop_store_app/features/product/presentation/product_cart_action.dart';
import 'package:mobishop_store_app/features/cart/presentation/adapters/product_purchase_selection.dart'
    show CartActionResult;
import 'dart:async';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import '../../../support/viewport_rotation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/product/presentation/product_image_gallery.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';
import 'package:mobishop_store_app/shared/widgets/common/cached_product_image_preview.dart';
import 'package:mobishop_store_app/features/product/presentation/widgets/product_option_tiles.dart';
import 'package:mobishop_store_app/features/product/presentation/widgets/unavailable_product_option.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_attribute.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_variation.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/core/network/store_api_exception.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_category.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_filter_options.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_card.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_recommendations.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/product/application/product_detail_controller.dart';
import 'package:mobishop_store_app/features/product/presentation/product_detail_screen.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/cms_page_chrome.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/preview_edit_region.dart';

import '../support/product_test_data.dart';

class _PendingRecommendations extends ProductFakeCatalogRepository {
  final ready = Completer<void>();

  @override
  Future<CatalogPage<CatalogProduct>> getProducts(
    CatalogProductQuery query,
  ) async {
    await ready.future;
    return super.getProducts(query);
  }
}

void main() {
  testWidgets(
    'product offer shows public code without cart progress or unverified savings',
    (tester) async {
      _useTallSurface(tester);
      final product = CatalogProductModel.fromJson({
        'id': 42,
        'name': 'Cotton dress',
        'is_in_stock': true,
        'prices': {
          'price': '25900',
          'currency_code': 'EGP',
          'currency_minor_unit': 2,
        },
        'extensions': {
          'woomobile': {
            'offers': [
              {
                'id': 'public',
                'kind': 'none',
                'status': 'eligible',
                'title': 'Weekend',
                'title_ar': 'عروض الجمعة',
                'code': 'FRIDAY',
                'display': {'show_code': true, 'show_apply': true},
              },
              {
                'id': 'ignore',
                'kind': 'quantity',
                'status': 'progress',
                'title': 'Private',
                'current': 1,
                'target': 4,
              },
              {
                'id': 'applied',
                'kind': 'none',
                'status': 'applied',
                'title': 'Unverified',
              },
            ],
          },
        },
      }).toEntity();
      await tester.pumpWidget(
        _testApp(
          ProductDetailScreen(
            productId: product.id,
            repository: ProductFakeCatalogRepository(product: product),
          ),
          locale: const Locale('ar'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('عروض الجمعة'), findsOneWidget);
      expect(find.text('FRIDAY'), findsOneWidget);
      expect(find.text('تطبيق العرض'), findsNothing);
      expect(find.text('تم تطبيق العرض'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('store-offer-public')),
          matching: find.byType(LinearProgressIndicator),
        ),
        findsNothing,
      );
      expect(find.text('Private'), findsNothing);
      expect(find.text('Unverified'), findsNothing);
      expect(product.prices.priceMinor, '25900');
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.tap(find.text('FRIDAY'));
      await tester.pumpAndSettle();
      expect(copied, 'FRIDAY');
      expect(find.text('تم نسخ الكود'), findsOneWidget);
    },
  );

  testWidgets('product headings and price follow the active language', (
    tester,
  ) async {
    _useTallSurface(tester);
    const product = CatalogProduct(
      id: 42,
      name: 'Everyday Dress',
      slug: 'everyday-dress',
      type: 'variable',
      description: 'Soft cotton',
      prices: CatalogMoney(
        currencyCode: 'EGP',
        currencySymbol: 'EGP',
        currencyPrefix: 'EGP',
        currencyMinorUnit: 0,
        priceMinor: '259',
      ),
      attributes: [sizeAttribute, colorAttribute],
      variations: testVariations,
    );
    final repository = ProductFakeCatalogRepository(
      product: product,
      variations: testVariations,
    );
    final screen = ProductDetailScreen(
      productId: product.id,
      repository: repository,
    );
    for (final ar in [false, true, false]) {
      await tester.pumpWidget(
        _testApp(screen, locale: Locale(ar ? 'ar' : 'en')),
      );
      await tester.pumpAndSettle();

      expect(find.text(ar ? 'نظرة عامة' : 'Overview'), findsOneWidget);
      expect(find.text(ar ? 'نرشح لك' : 'Recommend'), findsOneWidget);
      expect(
        find.text(ar ? 'تفاصيل المنتج' : 'Product Details'),
        findsOneWidget,
      );
      expect(find.text(ar ? 'اللون' : 'Color'), findsOneWidget);
      expect(find.text(product.name), findsOneWidget);
      final size = find.text(ar ? 'المقاس' : 'Size');
      final price = tester.widget<Text>(
        find.byKey(const Key('product-current-price')),
      );
      final heading = Theme.of(tester.element(size)).textTheme.titleMedium!;
      expect(price.data, ar ? '259 ج.م' : 'EGP 259');
      expect(price.style?.color, heading.color);
      expect(price.style?.color, tester.widget<Text>(size).style?.color);
    }
  });

  testWidgets('custom product headings and other currencies stay intact', (
    tester,
  ) async {
    _useTallSurface(tester);
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: ProductFakeCatalogRepository(),
        ),
        locale: const Locale('ar'),
        productLayout: _withPresentation({
          'product_tabs': {
            'tabs_json': [
              {'target': 'overview', 'label': 'In focus'},
              {'target': 'recommend', 'label': 'Complete the look'},
            ],
          },
          'description': {
            'details_label': 'Fabric and care',
            'accordion': false,
          },
          'reviews': {'title': 'Customer opinions'},
        }),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('In focus'), findsOneWidget);
    expect(find.text('Complete the look'), findsOneWidget);
    expect(find.text('Fabric and care'), findsOneWidget);
    expect(find.text('Customer opinions (18)'), findsOneWidget);
    final price = find.byKey(const Key('product-current-price'));
    expect(tester.widget<Text>(price).data, r'$79.99');
  });

  for (final language in ['en', 'ar']) {
    testWidgets(
      'quantity rejection is local, small and lasts three seconds ($language)',
      (tester) async {
        _useTallSurface(tester);
        await tester.pumpWidget(
          _testApp(
            ProductDetailScreen(
              productId: simpleProduct.id,
              repository: ProductFakeCatalogRepository(),
              onAddToCart: productCartAction(
                (_) async => const CartActionResult.failure(
                  'لا يمكنك إضافة هذه الكمية من &quot;دفاية قطيفة&quot; لأن المخزون منخفض.',
                  isStockError: true,
                ),
              ),
            ),
            locale: Locale(language),
            productLayout: _productLayoutWithQuantity(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('add-to-cart-button')));
        await tester.pump();
        final warning = find.byKey(const Key('add-to-cart-error'));
        final label = tester.widget<Text>(warning);
        expect(
          label.data,
          language == 'ar'
              ? 'الكمية المطلوبة غير متاحة.'
              : 'This quantity is unavailable.',
        );
        expect(label.style?.fontSize, 12);
        await tester.pump(const Duration(milliseconds: 2999));
        expect(warning, findsOneWidget);
        await tester.pump(const Duration(milliseconds: 1));
        expect(warning, findsNothing);
        expect(find.byKey(const Key('add-to-cart-button')), findsOneWidget);
      },
    );
  }

  testWidgets('a previous stock warning cannot clear an uncertain write', (
    tester,
  ) async {
    _useTallSurface(tester);
    var writes = 0;
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: ProductFakeCatalogRepository(),
          onAddToCart: productCartAction(
            (_) async => ++writes == 1
                ? const CartActionResult.failure('stock', isStockError: true)
                : const CartActionResult.failure(
                    'Check the cart before trying again.',
                  ),
          ),
        ),
        productLayout: _productLayoutWithQuantity(),
      ),
    );
    await tester.pumpAndSettle();
    final submit = find.byKey(const Key('add-to-cart-button'));
    await tester.tap(submit);
    await tester.pump();
    await tester.tap(find.byKey(const Key('quantity-increment')));
    await tester.pump();
    expect(find.byKey(const Key('add-to-cart-error')), findsNothing);
    await tester.tap(submit);
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Check the cart before trying again.'), findsOneWidget);
  });

  testWidgets('early Recommend tap keeps the first two rows in view', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 890);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _PendingRecommendations()
      ..relatedProducts = List.generate(
        12,
        (i) => CatalogProduct(
          id: 500 + i,
          name: 'Suggested item $i',
          slug: 'suggested-$i',
          type: 'simple',
          prices: testMoney,
        ),
      );
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: repository,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final tab = find.text('Recommend');
    await tester.ensureVisible(tab);
    await tester.pump();
    await tester.tap(tab);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    repository.ready.complete();
    await tester.pumpAndSettle();
    final title = tester.getRect(
      find.byKey(const Key('related-products-button')),
    );
    final viewport = tester.getRect(
      find.byKey(const Key('product-detail-scroll')),
    );
    final tabBottom = tester.getBottomLeft(tab).dy;
    expect(title.top, inInclusiveRange(tabBottom, tabBottom + 80));
    final cards = find.byType(CatalogProductCard);
    for (var i = 0; i < 4; i++) {
      // Card footers vary across merchant themes. Verify the actual photo
      // region of every visible card below the tab, including row two.
      final region = find.descendant(
        of: cards.at(i),
        matching: find.byType(AspectRatio),
      );
      final bounds = tester.getRect(region.first);
      expect(bounds.top, greaterThanOrEqualTo(title.bottom));
      expect(bounds.bottom, lessThanOrEqualTo(viewport.bottom));
    }
    expect(repository.relatedQueries, hasLength(1));
  });

  for (final locale in ['en', 'ar']) {
    testWidgets('brand and product type links follow platform in $locale', (
      tester,
    ) async {
      final isArabic = locale == 'ar';
      await tester.binding.setSurfaceSize(const Size(390, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const tag = CatalogTagOption(id: 243, label: 'ملابس شتوي & نوم');
      final repository = ProductFakeCatalogRepository(
        product: CatalogProduct(
          id: 41,
          name: 'Everyday Dress',
          slug: 'everyday-dress',
          type: 'simple',
          prices: testMoney,
          brands: const [
            CatalogCategory(id: 7, name: 'G&amp;S', slug: 'kidia'),
          ],
          tags: [
            if (isArabic)
              const CatalogTagOption(
                id: 242,
                label: 'مجموعة الملابس الشتوية الجديدة',
              ),
            tag,
          ],
        ),
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) =>
                ProductDetailScreen(productId: 41, repository: repository),
          ),
          GoRoute(
            path: '/brand/:brandId',
            builder: (context, state) => Scaffold(
              body: Text(
                '${state.pathParameters['brandId']} ${state.uri.queryParameters['name']}',
              ),
            ),
          ),
          GoRoute(
            path: '/tag/:tagId',
            builder: (context, state) => Scaffold(
              body: Text(
                '${state.pathParameters['tagId']} ${state.uri.queryParameters['name']}',
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cmsPageLayoutProvider(
              'product',
            ).overrideWithValue(AsyncData(CmsPageLayout.fallback('product'))),
          ],
          child: MaterialApp.router(
            locale: Locale(locale),
            supportedLocales: const [Locale('en'), Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final brand = find.byKey(const Key('product-brand-section'));
      final brandLink = find.byKey(const ValueKey('product-brand-7'));
      final tagLink = find.byKey(ValueKey('product-tag-${tag.id}'));
      final brandName = find.descendant(of: brand, matching: find.text('G&S'));
      final tagLabel = find.descendant(
        of: tagLink,
        matching: find.text(tag.label),
      );
      final tagsHeading = find.descendant(
        of: find.byKey(const Key('product-tags-section')),
        matching: find.text(isArabic ? 'نوع المنتج:' : 'Product type:'),
      );
      expect(
        tester.widget<Text>(tagLabel).style,
        tester.widget<Text>(brandName).style,
      );
      final types = find.byKey(const Key('product-tags-section'));
      for (final width in [320.0, 390.0]) {
        await tester.binding.setSurfaceSize(Size(width, 1800));
        await tester.pumpAndSettle();
        final tagBounds = tester.getRect(tagLabel);
        expect(tagBounds.left, greaterThanOrEqualTo(0));
        expect(tagBounds.right, lessThanOrEqualTo(width));
        expect(tester.widget<Text>(tagLabel).maxLines, 1);
        expect(tester.widget<Text>(tagLabel).softWrap, isFalse);
        expect(
          tester.getCenter(tagLabel).dy,
          closeTo(tester.getCenter(brandName).dy, 0.5),
        );
        expect(tagLink.hitTestable(), findsOneWidget);
        expect(
          isArabic
              ? tester.getTopLeft(brand).dx - tester.getTopRight(types).dx
              : tester.getTopLeft(types).dx - tester.getTopRight(brand).dx,
          closeTo(24, 0.01),
        );
        expect(tester.takeException(), isNull);
      }
      await tester.binding.setSurfaceSize(const Size(1024, 1800));
      await tester.pumpAndSettle();
      // A compact brand and name retain the original single-line spacing.

      expect(
        isArabic
            ? tester.getTopLeft(brandName).dx -
                  tester.getTopRight(tagsHeading).dx
            : tester.getTopLeft(tagsHeading).dx -
                  tester.getTopRight(brandName).dx,
        closeTo(24, 0.01),
      );
      expect(
        tester.getSize(brand).height,
        tester.getSize(brandName).height + 20,
      );
      await tester.binding.setSurfaceSize(const Size(390, 1800));
      await tester.pumpAndSettle();
      if (AppConfig.commercePlatform == CommercePlatform.wooCommerce) {
        await tester.tap(brandLink);
        await tester.pumpAndSettle();
        expect(find.text('7 G&S'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
      } else {
        expect(brandLink, findsNothing);
        await tester.tap(brandName);
        await tester.pumpAndSettle();
        expect(router.canPop(), isFalse);
        expect(brandName, findsOneWidget);
      }

      // All product types must be reachable without swiping the row.
      if (isArabic) {
        expect(
          find.byKey(const ValueKey('product-tag-242')).hitTestable(),
          findsOneWidget,
        );
      }
      expect(tagLink.hitTestable(), findsOneWidget);
      await tester.tap(tagLink);
      await tester.pumpAndSettle();
      expect(find.text('243 ${tag.label}'), findsOneWidget);
    });
  }

  const saleProduct = CatalogProduct(
    id: 41,
    name: 'Baby outfit',
    slug: 'baby-outfit',
    type: 'simple',
    prices: testMoney,
    averageRating: 4.9,
    reviewCount: 707,
    sku: 'JU43-1',
    ean: '13229',
    brands: [CatalogCategory(id: 7, name: 'Kidia', slug: 'kidia')],
    tags: [CatalogTagOption(id: 243, label: 'Winter collection')],
  );
  for (final language in ['ar', 'en']) {
    testWidgets('product price and code pairs stay inline in $language', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 1700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _testApp(
          ProductDetailScreen(
            productId: saleProduct.id,
            repository: ProductFakeCatalogRepository(product: saleProduct),
          ),
          locale: Locale(language),
          productLayout: _withPresentation({
            'product_summary': {
              'show_sku': true,
              'show_ean': true,
              'show_regular_price': true,
              'show_price': true,
              'show_rating': true,
            },
          }),
        ),
      );
      await tester.pumpAndSettle();
      final sku = find.byKey(const Key('product-sku'));
      final code = find.byKey(const Key('product-ean'));
      final price = find.byKey(const Key('product-current-price'));
      final previous = find.byKey(const Key('product-regular-price'));
      final panel = find.byKey(const Key('product-brand-section'));
      final brand = find.text(
        language == 'ar' ? 'العلامة التجارية:' : 'Brand:',
      );
      final type = find.text(
        language == 'ar' ? 'نوع المنتج:' : 'Product type:',
      );
      double start(Finder widget) => language == 'ar'
          ? tester.getRect(widget).right
          : tester.getRect(widget).left;
      for (final width in [320.0, 390.0]) {
        await tester.binding.setSurfaceSize(Size(width, 1700));
        await tester.pumpAndSettle();
        for (final (first, next) in [(price, previous), (sku, code)]) {
          final a = tester.getRect(first);
          final b = tester.getRect(next);
          expect(a.center.dy, closeTo(b.center.dy, 0.5));
          expect(
            language == 'ar' ? a.left > b.right : b.left > a.right,
            isTrue,
          );
        }
        expect(start(sku), closeTo(start(brand), 0.01));
        expect(start(code), closeTo(start(type), 0.01));
        expect(
          tester.getRect(sku).expandToInclude(tester.getRect(code)).top -
              tester
                  .getRect(panel)
                  .expandToInclude(
                    tester.getRect(
                      find.byKey(const Key('product-tags-section')),
                    ),
                  )
                  .bottom,
          closeTo(8, 0.5),
        );
        expect(
          tester.getRect(price).bottom,
          lessThan(tester.getRect(brand).top),
        );
        expect(tester.takeException(), isNull);
      }
      await tester.ensureVisible(code);
      await tester.pumpAndSettle();
      expect(code.hitTestable(), findsOneWidget);
      expect(start(sku), closeTo(start(brand), 0.01));
      expect(start(code), closeTo(start(type), 0.01));
      expect(
        tester.widget<Text>(previous).style?.decoration,
        TextDecoration.lineThrough,
      );
      expect(tester.widget<Text>(sku).data, contains('JU43-1'));
      expect(tester.widget<Text>(code).data, contains('13229'));
    });
  }

  for (final language in ['ar', 'en']) {
    final rtl = language == 'ar';
    double start(WidgetTester tester, Finder finder) {
      final rect = tester.getRect(finder);
      return rtl ? rect.right : rect.left;
    }

    for (final showSku in [true, false]) {
      testWidgets(
        'a single code starts the row in $language when SKU=$showSku',
        (tester) async {
          _useTallSurface(tester);
          await tester.pumpWidget(
            _testApp(
              ProductDetailScreen(
                productId: saleProduct.id,
                repository: ProductFakeCatalogRepository(product: saleProduct),
              ),
              locale: Locale(language),
              productLayout: _withPresentation({
                'product_summary': {'show_sku': showSku, 'show_ean': !showSku},
              }),
            ),
          );
          await tester.pumpAndSettle();
          final heading = find.text(rtl ? 'العلامة التجارية:' : 'Brand:');
          final code = find.byKey(Key(showSku ? 'product-sku' : 'product-ean'));
          final absent = find.byKey(
            Key(showSku ? 'product-ean' : 'product-sku'),
          );
          expect(absent, findsNothing);
          expect(start(tester, code), closeTo(start(tester, heading), 0.01));
          expect(
            tester.getRect(code).top,
            greaterThan(tester.getRect(heading).bottom),
          );
        },
      );
    }

    testWidgets(
      'a missing brand leaves product type at the start in $language',
      (tester) async {
        _useTallSurface(tester);
        const product = CatalogProduct(
          id: 41,
          name: 'Baby outfit',
          slug: 'baby-outfit',
          type: 'simple',
          prices: testMoney,
          sku: 'JU43-1',
          ean: '13229',
          tags: [CatalogTagOption(id: 243, label: 'Winter collection')],
        );
        await tester.pumpWidget(
          _testApp(
            ProductDetailScreen(
              productId: product.id,
              repository: ProductFakeCatalogRepository(product: product),
            ),
            locale: Locale(language),
            productLayout: _withPresentation({
              'product_summary': {'show_sku': true, 'show_ean': true},
            }),
          ),
        );
        await tester.pumpAndSettle();
        final type = find.text(rtl ? 'نوع المنتج:' : 'Product type:');
        final sku = find.byKey(const Key('product-sku'));
        expect(find.byKey(const Key('product-brand-section')), findsNothing);
        expect(find.byKey(const Key('product-ean')), findsOneWidget);
        expect(start(tester, type), closeTo(start(tester, sku), 0.01));
        expect(
          find.byKey(const Key('product-tag-243')).hitTestable(),
          findsOneWidget,
        );
      },
    );

    testWidgets('long metadata fits two complete lines in $language', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final brand = rtl
          ? 'العلامة التجارية لملابس الأطفال الشتوية'
          : 'The Children’s Clothing Company';
      final type = rtl
          ? 'ملابس الأطفال الشتوية بأكمام طويلة'
          : 'Long sleeved winter outfit for children';
      const sku = 'WINTER-COLLECTION-001-ADDITIONAL-SIZE-XL';
      const barcode = '00730157438945299100346789123';
      final product = CatalogProduct(
        id: 41,
        name: 'Baby outfit',
        slug: 'baby-outfit',
        type: 'simple',
        prices: testMoney,
        sku: sku,
        ean: barcode,
        brands: [CatalogCategory(id: 7, name: brand, slug: 'winter')],
        tags: [CatalogTagOption(id: 243, label: type)],
      );
      await tester.pumpWidget(
        _testApp(
          ProductDetailScreen(
            productId: product.id,
            repository: ProductFakeCatalogRepository(product: product),
          ),
          locale: Locale(language),
          productLayout: _withPresentation({
            'product_summary': {'show_sku': true, 'show_ean': true},
          }),
        ),
      );
      await tester.pumpAndSettle();
      final brandCaption = find.text(rtl ? 'العلامة التجارية:' : 'Brand:');
      final typeCaption = find.text(rtl ? 'نوع المنتج:' : 'Product type:');
      final skuText = find.text(rtl ? 'رمز المنتج: $sku' : 'SKU: $sku');
      final barcodeText = find.text(
        rtl ? 'الباركود: $barcode' : 'Barcode: $barcode',
      );
      for (final line in [
        [brandCaption, find.text(brand), typeCaption, find.text(type)],
        [skuText, barcodeText],
      ]) {
        Rect? previous;
        for (final item in line) {
          final text = tester.widget<Text>(item);
          expect(text.maxLines, 1);
          expect(text.softWrap, isFalse);
          final rect = tester.getRect(item);
          expect(rect.width, greaterThan(0));
          expect(rect.width, lessThan(tester.getSize(item).width));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(320));
          if (previous != null) {
            expect(rect.center.dy, closeTo(previous.center.dy, 0.5));
            expect(
              rtl ? rect.right < previous.left : rect.left > previous.right,
              isTrue,
            );
          }
          previous = rect;
        }
      }
      expect(
        start(tester, skuText),
        closeTo(start(tester, brandCaption), 0.01),
      );
      expect(
        start(tester, barcodeText),
        closeTo(start(tester, typeCaption), 0.01),
      );
      expect(
        tester.getRect(skuText).top,
        greaterThan(tester.getRect(brandCaption).bottom),
      );
      expect(
        find.byKey(const Key('product-tag-243')).hitTestable(),
        findsOneWidget,
      );
      if (AppConfig.commercePlatform == CommercePlatform.wooCommerce) {
        expect(
          find.byKey(const Key('product-brand-7')).hitTestable(),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final (sku, ean) in [(true, false), (false, true), (false, false)]) {
    testWidgets('codes without brand respect SKU=$sku and barcode=$ean', (
      tester,
    ) async {
      _useTallSurface(tester);
      await tester.pumpWidget(
        _testApp(
          ProductDetailScreen(
            productId: saleProduct.id,
            repository: ProductFakeCatalogRepository(product: saleProduct),
          ),
          productLayout: _withPresentation({
            'product_summary': {
              'show_brand': false,
              'show_tags': false,
              'show_sku': sku,
              'show_ean': ean,
              'show_regular_price': false,
              'show_price': true,
            },
          }),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('product-brand-section')), findsNothing);
      expect(find.byKey(const Key('product-current-price')), findsOneWidget);
      expect(find.byKey(const Key('product-regular-price')), findsNothing);
      expect(
        find.byKey(const Key('product-sku')),
        sku ? findsOneWidget : findsNothing,
      );
      expect(
        find.byKey(const Key('product-ean')),
        ean ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  const taxonomyProduct = CatalogProduct(
    id: 41,
    name: 'Everyday Dress',
    slug: 'everyday-dress',
    type: 'simple',
    prices: testMoney,
    brands: [CatalogCategory(id: 7, name: 'Kidia', slug: 'kidia')],
    tags: [CatalogTagOption(id: 243, label: 'Winter collection')],
  );

  for (final (showBrand, showTags) in [
    (true, false),
    (false, true),
    (false, false),
  ]) {
    testWidgets(
      'Product Information controls Brand ($showBrand) and Tags ($showTags) independently',
      (tester) async {
        _useTallSurface(tester);
        await tester.pumpWidget(
          _testApp(
            ProductDetailScreen(
              productId: taxonomyProduct.id,
              repository: ProductFakeCatalogRepository(
                product: taxonomyProduct,
              ),
            ),
            productLayout: _withPresentation({
              'product_summary': {
                'show_brand': showBrand,
                'show_tags': showTags,
              },
            }),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('product-brand-section')),
          showBrand ? findsOneWidget : findsNothing,
        );
        expect(
          find.byKey(const Key('product-tags-section')),
          showTags ? findsOneWidget : findsNothing,
        );
      },
    );
  }

  if (AppConfig.isCmsPreview) {
    testWidgets(
      'brand and tags pencil opens the Product Information settings',
      (tester) async {
        _useTallSurface(tester);
        final edits = <PreviewEditSelection>[];
        await tester.pumpWidget(
          _testApp(
            PreviewEditInspector(
              onEdit: edits.add,
              child: ProductDetailScreen(
                productId: taxonomyProduct.id,
                repository: ProductFakeCatalogRepository(
                  product: taxonomyProduct,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final panel = find.byKey(const Key('product-brand-section'));
        final center = tester.getCenter(panel);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: center);
        addTearDown(mouse.removePointer);
        await mouse.moveTo(center);
        await tester.pump();

        final pencil = tester.getCenter(
          find.byKey(const Key('preview-edit-button')),
        );
        await mouse.moveTo(pencil);
        await tester.pump();
        await mouse.down(pencil);
        await mouse.up();
        await tester.pump();
        expect(edits.single.page, 'product');
        expect(edits.single.target, 'product_summary');
      },
    );
  }

  for (final addImage in [false, true]) {
    testWidgets(
      'fresh gallery resets changed images with same first ($addImage)',
      (tester) async {
        _useTallSurface(tester);
        final repository = _PendingImageRepository()..imageCount = 2;
        await tester.pumpWidget(
          _testApp(ProductDetailScreen(productId: 41, repository: repository)),
        );
        await tester.pump();
        await tester.drag(find.byType(PageView).first, const Offset(-750, 0));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        final images = repository.cachedProductImages(41);
        repository.pending.complete(
          CatalogProduct(
            id: 41,
            name: 'Updated images',
            slug: 'updated',
            type: 'simple',
            prices: testMoney,
            images: [
              images.first,
              if (addImage) images.last,
              CatalogImage(source: Uri.parse('https://example.com/new.png')),
            ],
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        final pager = tester.widget<PageView>(find.byType(PageView).first);
        expect(pager.controller!.page!.round() % (addImage ? 3 : 2), 0);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'loading gallery retains the selected original when details arrive',
    (tester) async {
      _useTallSurface(tester);
      final repository = _PendingImageRepository()..imageCount = 2;
      await tester.pumpWidget(
        _testApp(ProductDetailScreen(productId: 41, repository: repository)),
      );
      await tester.pump();
      await tester.drag(find.byType(PageView).first, const Offset(-750, 0));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final before = tester.widget<PageView>(find.byType(PageView).first);
      final selectedPage = before.controller!.page;
      expect(selectedPage!.round() % 2, 1);
      repository.pending.complete(
        CatalogProduct(
          id: 41,
          name: 'Fresh gallery product',
          slug: 'fresh',
          type: 'simple',
          prices: testMoney,
          isInStock: true,
          images: repository.cachedProductImages(41),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Fresh gallery product'), findsOneWidget);
      final after = tester.widget<PageView>(find.byType(PageView).first);
      expect(after.controller, same(before.controller));
      expect(after.controller!.page!.round(), selectedPage.round());
      await tester.tap(find.byKey(const Key('open-product-image-1')).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final fullScreen = tester.widget<ProductImageGallery>(
        find.byType(ProductImageGallery),
      );
      expect(fullScreen.initialIndex, 1);
      expect(
        fullScreen.images[1].source.toString(),
        'https://example.com/second-41.png',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'scrolling a loading preview cannot hide the first purchase bar',
    (tester) async {
      tester.view.physicalSize = const Size(390, 450);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _PendingImageRepository();
      await tester.pumpWidget(
        _testApp(
          ProductDetailScreen(productId: 41, repository: repository),
          productLayout: _liveStyleProductLayout(
            footerSettings: {'hide_on_scroll': true},
          ),
        ),
      );
      await tester.pump();
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -200),
      );
      await tester.pump(const Duration(seconds: 1));
      repository.pending.complete(simpleProduct);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('add-to-cart-button')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'listed image starts before detail data without exposing purchase',
    (tester) async {
      _useTallSurface(tester);
      final repository = _PendingImageRepository();
      await tester.pumpWidget(
        _testApp(
          ProductDetailScreen(
            productId: 41,
            repository: repository,
            onAddToCart: (_) async {},
          ),
        ),
      );
      await tester.pump();
      final main = tester.widget<AppNetworkImage>(
        find.byKey(const Key('product-image-0')),
      );
      expect(main.imageUrl, 'https://example.com/original-41.png');
      expect(main.decodeAtDisplaySize, isFalse);
      expect(
        (main.placeholder as CachedProductImagePreview).imageUrl,
        'https://example.com/card-41.png',
      );
      expect(
        (main.placeholder as CachedProductImagePreview).fallbackImageUrl,
        'https://example.com/compact-41.png',
      );
      expect(find.byKey(const Key('add-to-cart-button')), findsNothing);
      expect(find.text(simpleProduct.name), findsNothing);
      expect(repository.productCalls, 1);
      repository.pending.complete(simpleProduct);
      await tester.pumpAndSettle();
      expect(find.text(simpleProduct.name), findsOneWidget);
      expect(find.byKey(const Key('product-image-0')), findsNothing);
      expect(find.byKey(const Key('add-to-cart-button')), findsOneWidget);
    },
  );

  testWidgets('failed detail removes preview and retry waits for fresh data', (
    tester,
  ) async {
    _useTallSurface(tester);
    final repository = _PendingImageRepository();
    await tester.pumpWidget(
      _testApp(ProductDetailScreen(productId: 41, repository: repository)),
    );
    await tester.pump();
    expect(find.byKey(const Key('product-image-0')), findsOneWidget);
    repository.pending.completeError(
      const CatalogRepositoryException(
        kind: StoreApiFailureKind.connection,
        message: 'Offline preview test',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product-image-0')), findsNothing);
    expect(find.text('Offline preview test'), findsOneWidget);
    repository.pending = Completer<CatalogProduct>();
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.byKey(const Key('product-image-0')), findsOneWidget);
    expect(find.byKey(const Key('add-to-cart-button')), findsNothing);
    repository.pending.complete(simpleProduct);
    await tester.pumpAndSettle();
    expect(find.text(simpleProduct.name), findsOneWidget);
  });

  testWidgets('loading preview follows product and repository changes', (
    tester,
  ) async {
    _useTallSurface(tester);
    final first = _PendingImageRepository();
    final second = _PendingImageRepository();
    Future<void> show(int id, _PendingImageRepository repository) async {
      await tester.pumpWidget(
        _testApp(ProductDetailScreen(productId: id, repository: repository)),
      );
      await tester.pump();
    }

    await show(41, first);
    expect(
      tester
          .widget<AppNetworkImage>(find.byKey(const Key('product-image-0')))
          .imageUrl,
      'https://example.com/original-41.png',
    );
    await show(42, second);
    first.pending.complete(simpleProduct);
    await tester.pump();
    expect(
      tester
          .widget<AppNetworkImage>(find.byKey(const Key('product-image-0')))
          .imageUrl,
      'https://example.com/original-42.png',
    );
    expect(find.text(simpleProduct.name), findsNothing);
    second.imagesAvailable = false;
    await show(42, second);
    expect(find.byKey(const Key('product-image-0')), findsNothing);
    second.pending.complete(simpleProduct);
    await tester.pumpAndSettle();
  });

  testWidgets('gallery and sticky tabs honor shared element styling', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final repository = _PendingImageRepository();
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: repository,
        ),
        productLayout: _withPresentation({
          'image_gallery': {
            'aspect_ratio': 1,
            'background_color': '#F0D7CA',
            'padding_horizontal': 16,
            'padding_vertical': 5,
            'space_up': 8,
            'space_down': 6,
            'margin_top': 3,
            'margin_bottom': 7,
          },
          'product_tabs': {
            'background_color': '#137469',
            'height': 52,
            'padding_horizontal': 12,
            'padding_vertical': 5,
            'space_up': 7,
            'space_down': 11,
          },
        }),
      ),
    );
    await tester.pump();

    Finder frame(String componentId) => find.byWidgetPredicate(
      (widget) =>
          widget is CmsElementFrame && widget.component.id == componentId,
    );
    final galleryFrame = frame('image_gallery');
    final image = find.byKey(const Key('product-image-0'));
    expect(tester.getSize(image).width, 358);
    final galleryTransform = tester.widget<Transform>(
      find.descendant(of: galleryFrame, matching: find.byType(Transform)).first,
    );
    expect(galleryTransform.transform.entry(1, 3), 4);
    expect(
      find.descendant(
        of: galleryFrame,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Material && widget.color == const Color(0xFFF0D7CA),
        ),
      ),
      findsOneWidget,
    );

    repository.pending.complete(simpleProduct);
    await tester.pumpAndSettle();
    expect(galleryFrame, findsOneWidget);
    final aspectRatio = find.descendant(
      of: galleryFrame,
      matching: find.byType(AspectRatio),
    );
    expect(tester.getSize(aspectRatio).width, 358);
    expect(tester.getSize(galleryFrame).height, 382);

    final tabsFrame = frame('product_tabs');
    final tabs = find.byKey(const Key('product-tabs'));
    expect(tester.getSize(tabsFrame).height, 80);
    expect(tester.getSize(tabs), const Size(366, 52));
    expect(
      find.descendant(
        of: tabsFrame,
        matching: find.ancestor(
          of: tabs,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Material && widget.color == const Color(0xFF137469),
          ),
        ),
      ),
      findsWidgets,
    );
    await tester.drag(
      find.byKey(const Key('product-detail-scroll')),
      const Offset(0, -520),
    );
    await tester.pumpAndSettle();
    expect(tabs.hitTestable(), findsOneWidget);
    expect(tester.getSize(tabs).height, 52);
    expect(tester.takeException(), isNull);
  });

  for (final (locale, showColor) in [
    (const Locale('en'), true),
    (const Locale('ar'), true),
    (const Locale('ar'), false),
  ]) {
    testWidgets(
      'selected color uses its canonical option label (${locale.languageCode}, $showColor)',
      (tester) async {
        _useTallSurface(tester);
        const product = CatalogProduct(
          id: 88,
          name: 'Baby set',
          slug: 'baby-set',
          type: 'variable',
          prices: testMoney,
          isInStock: true,
          attributes: [
            CatalogProductAttribute(
              id: 1,
              name: 'اللون',
              taxonomy: 'pa_shade',
              hasVariations: true,
              terms: [
                CatalogAttributeTerm(id: 1, name: 'أزرق', slug: 'blue'),
                CatalogAttributeTerm(id: 2, name: 'أحمر', slug: 'red'),
              ],
            ),
          ],
        );
        await tester.pumpWidget(
          _testApp(
            ProductDetailScreen(
              productId: product.id,
              repository: ProductFakeCatalogRepository(
                product: product,
                variations: const [
                  CatalogVariation(
                    id: 99,
                    attributes: [
                      CatalogVariationAttribute(name: 'اللون', value: 'أزرق'),
                    ],
                  ),
                  CatalogVariation(
                    id: 100,
                    attributes: [
                      CatalogVariationAttribute(name: 'اللون', value: 'أحمر'),
                    ],
                  ),
                ],
              ),
            ),
            locale: locale,
            productLayout: _withPresentation({
              'product_summary': {'show_selected_color': showColor},
            }),
          ),
        );
        await tester.pumpAndSettle();

        final selected = find.byKey(const Key('product-selected-color'));
        expect(selected, findsNothing);
        await tester.tap(find.byKey(const Key('product-option-pa_shade-blue')));
        await tester.pumpAndSettle();
        if (showColor) {
          final name = locale.languageCode == 'ar' ? 'اللون' : 'Color';
          expect(tester.widget<Text>(selected).data, '$name   أزرق');
        } else {
          expect(selected, findsNothing);
        }
      },
    );
  }

  testWidgets('disabled gallery does not start a preview image', (
    tester,
  ) async {
    final repository = _PendingImageRepository();
    final base = CmsPageLayout.fallback('product');
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(productId: 41, repository: repository),
        productLayout: CmsPageLayout(
          page: base.page,
          header: base.header,
          footer: base.footer,
          elements: [
            for (final e in base.elements)
              CmsPageComponent(
                id: e.id,
                type: e.type,
                enabled: e.type == 'image_gallery' ? false : e.enabled,
                settings: e.settings,
              ),
          ],
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('product-image-0')), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    repository.pending.complete(simpleProduct);
    await tester.pumpAndSettle();
  });

  testWidgets(
    'thumbnail strip stays small while gallery keeps original images',
    (tester) async {
      _useTallSurface(tester);
      final images = [
        CatalogImage(
          source: Uri.parse('https://example.com/original-a.jpg'),
          thumbnail: Uri.parse('https://example.com/thumb-a.jpg'),
          cardVariant: Uri.parse('https://example.com/card-a.jpg'),
        ),
        CatalogImage(
          source: Uri.parse('https://example.com/original-b.jpg'),
          compactVariant: Uri.parse('https://example.com/compact-b.jpg'),
        ),
        CatalogImage(source: Uri.parse('https://example.com/original-c.jpg')),
      ];
      final product = CatalogProduct(
        id: 91,
        name: 'Gallery product',
        slug: 'gallery',
        type: 'simple',
        prices: testMoney,
        isInStock: true,
        images: images,
      );
      final base = CmsPageLayout.fallback('product');
      await tester.pumpWidget(
        _testApp(
          ProductDetailScreen(
            productId: product.id,
            repository: ProductFakeCatalogRepository(product: product),
          ),
          productLayout: CmsPageLayout(
            page: base.page,
            header: base.header,
            footer: base.footer,
            elements: [
              for (final e in base.elements)
                CmsPageComponent(
                  id: e.id,
                  type: e.type,
                  enabled: e.enabled,
                  settings: {
                    ...e.settings,
                    if (e.type == 'image_gallery') 'show_thumbnails': true,
                  },
                ),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final thumbnails = tester
          .widgetList<AppNetworkImage>(
            find.byWidgetPredicate(
              (w) => w is AppNetworkImage && w.width == 54,
            ),
          )
          .toList();
      expect(thumbnails.map((w) => w.imageUrl), [
        images[0].thumbnail.toString(),
        images[1].compactVariant.toString(),
        images[2].source.toString(),
      ]);
      expect(thumbnails.every((w) => w.decodeAtDisplaySize), isTrue);
      final main = tester.widget<AppNetworkImage>(
        find.byKey(const Key('product-image-0')),
      );
      expect(
        (main.placeholder as CachedProductImagePreview).imageUrl,
        images[0].cardVariant.toString(),
      );
      expect(
        tester
            .widget<AppNetworkImage>(find.byKey(const Key('product-image-0')))
            .imageUrl,
        images[0].source.toString(),
      );
      await tester.tap(find.byKey(const Key('open-product-image-0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final gallery = tester.widget<ProductImageGallery>(
        find.byType(ProductImageGallery),
      );
      expect(gallery.images.map((i) => i.source), images.map((i) => i.source));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('gallery follows color before size without enabling purchase', (
    tester,
  ) async {
    _useTallSurface(tester);
    final red = CatalogImage(
      source: Uri.parse('https://example.com/red.jpg'),
      thumbnail: Uri.parse('https://example.com/red.jpg'),
      compactVariant: Uri.parse('https://example.com/red-compact.jpg'),
    );
    final blue = CatalogImage(
      source: Uri.parse('https://example.com/blue.jpg'),
    );
    final repository = ProductFakeCatalogRepository(
      product: variableProduct,
      variations: [
        for (final variation in testVariations)
          CatalogVariation(
            id: variation.id,
            attributes: variation.attributes,
            isInStock: variation.isInStock,
            image: variation.id == 103 ? blue : red,
          ),
      ],
    );
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: variableProduct.id,
          repository: repository,
        ),
        productLayout: CmsPageLayout(
          page: 'product',
          header: CmsPageLayout.fallback('product').header,
          footer: CmsPageLayout.fallback('product').footer,
          elements: [
            for (final e in CmsPageLayout.fallback('product').elements)
              CmsPageComponent(
                id: e.id,
                type: e.type,
                enabled: e.enabled,
                settings: {
                  ...e.settings,
                  if (e.type == 'variations') 'style': 'tiles',
                },
              ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final controller = tester
        .widget<ProductOptionTiles>(find.byType(ProductOptionTiles).first)
        .controller;
    final redTile = find.descendant(
      of: find.byKey(const Key('product-option-pa_color-red')),
      matching: find.byType(AppNetworkImage),
    );
    expect(
      tester.widget<AppNetworkImage>(redTile).imageUrl,
      red.compactVariant.toString(),
    );
    await tester.tap(find.byKey(const Key('product-option-pa_color-red')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      tester
          .widget<AppNetworkImage>(
            find.byKey(const Key('product-image-0')).first,
          )
          .imageUrl,
      red.source.toString(),
    );
    expect(controller.canAddToCart, isFalse);
    controller.selectOption('pa_size', 's');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(controller.canAddToCart, isTrue);
    await tester.tap(find.byKey(const Key('product-option-pa_color-blue')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      tester
          .widget<AppNetworkImage>(
            find.byKey(const Key('product-image-0')).first,
          )
          .imageUrl,
      blue.source.toString(),
    );
    expect(controller.selectedAttributes.containsKey('pa_size'), isFalse);
    expect(controller.canAddToCart, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'tapping the actual product image opens zoom even with inline zoom off',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final product = CatalogProduct(
        id: 91,
        name: 'Gallery product',
        slug: 'gallery',
        type: 'simple',
        prices: testMoney,
        isInStock: true,
        images: [CatalogImage(source: Uri(), alt: 'Product photo')],
      );
      final base = CmsPageLayout.fallback('product');
      final layout = CmsPageLayout(
        page: base.page,
        header: base.header,
        footer: base.footer,
        elements: base.elements
            .map(
              (e) => CmsPageComponent(
                id: e.id,
                type: e.type,
                enabled: e.enabled,
                settings: {...e.settings, 'enable_zoom': false},
              ),
            )
            .toList(),
      );
      await tester.pumpWidget(
        _testApp(
          ProductDetailScreen(
            productId: 91,
            repository: ProductFakeCatalogRepository(product: product),
          ),
          productLayout: layout,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open-product-image-0')));
      await tester.pumpAndSettle();
      expect(find.byType(ProductImageGallery), findsOneWidget);
      expect(find.text('1 / 1'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ProductImageGallery), findsNothing);
      expect(find.byType(ProductDetailScreen), findsOneWidget);
    },
  );
  viewportRotationTests(
    'Product',
    (tester, size) => tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: ProductFakeCatalogRepository(),
        ),
      ),
    ),
  );
  for (final count in [4, 5, 7]) {
    testWidgets('compact sizes keep Brand close after $count sizes', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final product = CatalogProduct(
        id: 88,
        name: 'Baby set',
        slug: 'baby',
        type: 'variable',
        prices: testMoney,
        isInStock: true,
        brands: simpleProduct.brands,
        attributes: [
          CatalogProductAttribute(
            id: 1,
            name: 'Size',
            taxonomy: 'pa_size',
            hasVariations: true,
            terms: [
              for (var i = 1; i <= count; i++)
                CatalogAttributeTerm(id: i, name: '${i}Y', slug: '${i}y'),
            ],
          ),
        ],
      );
      final base = CmsPageLayout.fallback('product');
      final layout = CmsPageLayout(
        page: base.page,
        header: base.header,
        footer: base.footer,
        elements: base.elements
            .map(
              (e) => CmsPageComponent(
                id: e.id,
                type: e.type,
                enabled: e.enabled,
                settings: {
                  ...e.settings,
                  if (e.type == 'variations') ...{
                    'style': 'tiles',
                    'chip_height': 52,
                    'chip_radius': 8,
                  },
                  if (e.type == 'purchase_bar') 'show_quantity': false,
                },
              ),
            )
            .toList(),
      );
      await tester.pumpWidget(
        _testApp(
          ProductDetailScreen(
            productId: 88,
            repository: ProductFakeCatalogRepository(
              product: product,
              variations: [
                for (var i = 1; i <= count; i++)
                  CatalogVariation(
                    id: i,
                    attributes: [
                      CatalogVariationAttribute(name: 'Size', value: '${i}Y'),
                    ],
                  ),
              ],
            ),
          ),
          productLayout: layout,
        ),
      );
      await tester.pumpAndSettle();
      final first = find.byKey(const Key('product-option-pa_size-1y'));
      final last = find.byKey(Key('product-option-pa_size-${count}y'));
      expect(tester.getSize(first), const Size.square(52));
      if (count <= 5) {
        expect(tester.getTopLeft(last).dy, tester.getTopLeft(first).dy);
      } else {
        expect(
          tester.getTopLeft(last).dy,
          greaterThan(tester.getTopLeft(first).dy),
        );
      }
      final gap =
          tester.getTopLeft(find.byKey(const Key('product-brand-section'))).dy -
          tester.getBottomLeft(last).dy;
      expect(gap, inInclusiveRange(12, 32));
      expect(tester.takeException(), isNull);
    });
  }

  for (final customLabel in [false, true]) {
    testWidgets(
      'disabled reviews hide their navigation target (custom: $customLabel)',
      (tester) async {
        _useTallSurface(tester);
        final base = CmsPageLayout.fallback('product');
        for (final enabled in [true, false, true]) {
          final layout = CmsPageLayout(
            page: base.page,
            header: base.header,
            footer: base.footer,
            elements: base.elements
                .map(
                  (element) => CmsPageComponent(
                    id: element.id,
                    type: element.type,
                    enabled: element.id == 'reviews'
                        ? enabled
                        : element.enabled,
                    settings: {
                      ...element.settings,
                      if (customLabel && element.id == 'product_tabs')
                        'tabs_json': [
                          {'label': 'Overview', 'target': 'overview'},
                          {'label': 'Customer opinions', 'target': 'reviews'},
                        ],
                    },
                  ),
                )
                .toList(),
          );
          await tester.pumpWidget(
            _testApp(
              ProductDetailScreen(
                productId: simpleProduct.id,
                repository: ProductFakeCatalogRepository(),
              ),
              productLayout: layout,
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text(customLabel ? 'Customer opinions' : 'Reviews'),
            enabled ? findsWidgets : findsNothing,
          );
          expect(find.text('Overview'), findsOneWidget);
          expect(find.byType(CatalogRecommendations), findsOneWidget);
          if (enabled) {
            await tester.tap(
              find.text(customLabel ? 'Customer opinions' : 'Reviews').first,
            );
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
        }
      },
    );
  }

  testWidgets(
    'Recommend reaches an unvisited section after a long description on first tap',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final product = CatalogProduct(
        id: 404,
        name: 'Long description product',
        slug: 'long-product',
        type: 'simple',
        prices: testMoney,
        isInStock: true,
        isPurchasable: true,
        description: List.filled(80, 'Detailed product information.').join(' '),
      );
      final repository = ProductFakeCatalogRepository(product: product)
        ..relatedProducts = <CatalogProduct>[variableProduct];
      await tester.pumpWidget(
        _testApp(
          ProductDetailScreen(productId: product.id, repository: repository),
        ),
      );
      await tester.pumpAndSettle();
      final scrollable = find
          .descendant(
            of: find.byKey(const Key('product-detail-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      final position = tester.state<ScrollableState>(scrollable).position;
      expect(position.pixels, 0);
      // On a physical Android surface the gallery can exceed the viewport.
      // Reveal only the tabs; the related-products target remains unvisited.
      await tester.scrollUntilVisible(
        find.text('Recommend'),
        200,
        scrollable: scrollable,
      );
      await tester.tap(find.text('Recommend'));
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(1000));
      final target = tester.getRect(
        find.byKey(const Key('related-products-button')),
      );
      final viewport = tester.getRect(
        find.byKey(const Key('product-detail-scroll')),
      );
      expect(target.top, greaterThanOrEqualTo(viewport.top));
      expect(target.bottom, lessThan(viewport.bottom));
      expect(repository.relatedQueries, hasLength(1));
    },
  );

  testWidgets('Recommend keeps the title above a full 12-card grid visible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = ProductFakeCatalogRepository()
      ..relatedProducts = List.generate(
        12,
        (index) => CatalogProduct(
          id: 300 + index,
          name: 'Related item $index',
          slug: 'related-$index',
          type: 'simple',
          prices: testMoney,
        ),
      );
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tab = find.text('Recommend');
    await tester.ensureVisible(tab);
    await tester.tap(tab);
    await tester.pumpAndSettle();
    final title = tester.getRect(
      find.byKey(const Key('related-products-button')),
    );
    expect(title.top, greaterThanOrEqualTo(tester.getBottomLeft(tab).dy));
    final cards = find.byType(CatalogProductCard);
    expect(cards, findsNWidgets(12));
    final first = tester.getRect(cards.first);
    expect(first.top, greaterThanOrEqualTo(title.bottom));
    expect(
      first.bottom,
      lessThan(
        tester.getBottomLeft(find.byKey(const Key('product-detail-scroll'))).dy,
      ),
    );
  });

  testWidgets('related products use the repository even in CMS preview', (
    tester,
  ) async {
    _useTallSurface(tester);
    final repository = ProductFakeCatalogRepository()
      ..relatedProducts = <CatalogProduct>[variableProduct];
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(repository.relatedQueries, hasLength(1));
    expect(repository.relatedQueries.single.excludeIds, <int>[
      simpleProduct.id,
    ]);
    expect(repository.relatedQueries.single.perPage, 12);
    expect(
      tester
          .widget<CatalogProductCard>(find.byType(CatalogProductCard))
          .product
          .id,
      variableProduct.id,
    );
    expect(find.text('MobiShop everyday set'), findsNothing);
  });

  testWidgets('failed related products can retry without fabricated fallback', (
    tester,
  ) async {
    _useTallSurface(tester);
    final repository = ProductFakeCatalogRepository()
      ..relatedError = StateError('Catalog unavailable');
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('related-products-retry')), findsOneWidget);
    expect(find.byType(CatalogProductCard), findsNothing);
    repository.relatedError = null;
    repository.relatedProducts = <CatalogProduct>[variableProduct];
    await tester.ensureVisible(find.byKey(const Key('related-products-retry')));
    await tester.tap(find.byKey(const Key('related-products-retry')));
    await tester.pumpAndSettle();
    expect(repository.relatedQueries, hasLength(2));
    expect(find.byType(CatalogProductCard), findsOneWidget);
  });

  testWidgets('product share opens the real product link actions', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    final CatalogProduct shareProduct = CatalogProduct(
      id: 88,
      name: 'Share Dress',
      slug: 'share-dress',
      type: 'simple',
      permalink: Uri.parse('https://shop.example.com/product/فستان-جميل/'),
      prices: testMoney,
      isPurchasable: true,
      isInStock: true,
    );
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: shareProduct.id,
          repository: ProductFakeCatalogRepository(product: shareProduct),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('product-footer-icon-box-share')),
        matching: find.byType(IconButton),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('product-share-sheet')), findsOneWidget);
    expect(find.text('Share Dress'), findsWidgets);
    expect(find.byKey(const Key('share-facebook')), findsOneWidget);
    expect(find.byKey(const Key('share-whatsapp')), findsOneWidget);
    expect(find.byKey(const Key('share-messenger')), findsOneWidget);
    expect(find.byKey(const Key('share-copy-link')), findsOneWidget);
    expect(find.byKey(const Key('share-more')), findsOneWidget);
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.tap(find.byKey(const Key('share-copy-link')));
    await tester.pump();
    final sameStore =
        AppConfig.apiBaseUrl == 'https://shop.example.com' &&
        AppConfig.commercePlatform == CommercePlatform.wooCommerce;
    expect(
      copied,
      sameStore
          ? const bool.fromEnvironment('STORE_PRODUCT_APP_LINKS')
                ? 'https://shop.example.com/app/product/88'
                : 'https://shop.example.com/?p=88'
          : shareProduct.permalink.toString(),
    );
    for (final Key key in const <Key>[
      Key('share-copy-link'),
      Key('share-more'),
    ]) {
      final CircleAvatar action = tester.widget<CircleAvatar>(
        find.descendant(
          of: find.byKey(key),
          matching: find.byKey(const Key('share-action-circle')),
        ),
      );
      expect(action.backgroundColor, const Color(0xFFF1F2F3));
    }
  });

  testWidgets('renders product content and explains a disconnected cart', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: ProductFakeCatalogRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Everyday Dress'), findsWidgets);
    expect(find.byKey(const Key('product-current-price')), findsOneWidget);
    expect(find.text(r'$79.99'), findsOneWidget);
    expect(find.text('Soft & comfortable.'), findsNothing);
    expect(find.byKey(const Key('product-brand-section')), findsOneWidget);
    expect(find.text('MobiShop'), findsOneWidget);
    expect(find.text('Product'), findsNothing);
    expect(find.byKey(const Key('commerce-app-bar-title')), findsNothing);
    expect(find.byType(CmsPageAppBar), findsOneWidget);
    expect(find.text('In stock'), findsNothing);
    expect(find.byKey(const Key('product-tabs')), findsOneWidget);
    expect(find.byKey(const Key('product-reviews-button')), findsOneWidget);
    expect(find.byKey(const Key('related-products-button')), findsOneWidget);
    expect(find.byKey(const Key('add-to-cart-button')), findsOneWidget);
    expect(
      find.text('Cart connection is not available in this build yet.'),
      findsOneWidget,
    );

    final FilledButton button = tester.widget<FilledButton>(
      find.byKey(const Key('add-to-cart-button')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('wishlist heart reflects add and remove state', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    bool saved = false;
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: ProductFakeCatalogRepository(),
          isWishlisted: (int productId) async => saved,
          onWishlistToggle: (_) async {
            saved = !saved;
            return saved;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
    await tester.tap(find.byKey(const Key('product-wishlist-button')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    final IconButton added = tester.widget<IconButton>(
      find.byKey(const Key('product-wishlist-button')),
    );
    expect(added.color, Colors.red);

    await tester.tap(find.byKey(const Key('product-wishlist-button')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
    expect(saved, isFalse);
  });

  testWidgets('passes quantity to the add-to-cart integration callback', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    ProductPurchaseSelection? captured;
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: ProductFakeCatalogRepository(),
          onAddToCart: (ProductPurchaseSelection selection) async {
            captured = selection;
          },
        ),
        productLayout: _productLayoutWithQuantity(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('quantity-increment')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('add-to-cart-button')));
    await tester.pumpAndSettle();

    expect(captured?.productId, simpleProduct.id);
    expect(captured?.variationId, isNull);
    expect(captured?.quantity, 2);
    expect(find.text('Added to cart'), findsNothing);
    expect(find.text('تمت الإضافة إلى السلة'), findsNothing);
  });

  testWidgets('turning off inline quantity leaves the purchase footer active', (
    tester,
  ) async {
    ProductPurchaseSelection? purchased;
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: ProductFakeCatalogRepository(),
          onAddToCart: (selection) async {
            purchased = selection;
          },
        ),
        productLayout: _productLayoutWithQuantity(quantityEnabled: false),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('product-quantity')), findsNothing);
    await tester.tap(find.byKey(const Key('add-to-cart-button')));
    await tester.pumpAndSettle();
    expect(purchased?.productId, simpleProduct.id);
    expect(purchased?.quantity, 1);
  });

  testWidgets('disabling the footer leaves enabled inline quantity visible', (
    tester,
  ) async {
    _useTallSurface(tester);
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: ProductFakeCatalogRepository(),
          onAddToCart: (_) async {},
        ),
        productLayout: _productLayoutWithQuantity(footerEnabled: false),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('product-quantity')), findsOneWidget);
    expect(find.byKey(const Key('add-to-cart-button')), findsNothing);
  });

  for (final showAvailability in [false, true]) {
    testWidgets(
      'variant availability is independent from stepper (shown: $showAvailability)',
      (tester) async {
        _useTallSurface(tester);
        await tester.pumpWidget(
          _testApp(
            ProductDetailScreen(
              productId: variableProduct.id,
              repository: ProductFakeCatalogRepository(
                product: variableProduct,
                variations: [
                  for (final variation in testVariations)
                    CatalogVariation(
                      id: variation.id,
                      attributes: variation.attributes,
                      isInStock: variation.isInStock,
                      maxPurchaseQuantity: variation.id == 101 ? 8 : 2,
                    ),
                ],
              ),
              onAddToCart: (_) async {},
            ),
            productLayout: _productLayoutWithQuantity(
              quantityEnabled: false,
              variationSettings: {
                'show_quantity': !showAvailability,
                'show_available_quantity': showAvailability,
                'available_quantity_color': '#2F806E',
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final availability = find.byKey(
          const Key('selected-variation-available-quantity'),
        );
        final quantity = find.byKey(const Key('product-quantity'));
        final color = find.byKey(const Key('product-option-pa_color-blue'));
        final size = find.byKey(const Key('product-option-pa_size-m'));
        expect(availability, findsNothing);

        await tester.tap(find.byKey(const Key('add-to-cart-button')));
        await tester.pumpAndSettle();
        final sheet = find.byKey(const Key('product-options-sheet'));
        await tester.tap(find.descendant(of: sheet, matching: color));
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: sheet, matching: availability),
          findsNothing,
        );
        await tester.tap(find.descendant(of: sheet, matching: size));
        await tester.pumpAndSettle();

        final expectedNotice = showAvailability ? findsOneWidget : findsNothing;
        final expectedStepper = showAvailability
            ? findsNothing
            : findsOneWidget;
        final sheetNotice = find.descendant(of: sheet, matching: availability);
        expect(sheetNotice, expectedNotice);
        if (showAvailability) {
          expect(
            tester.widget<Text>(sheetNotice).style?.color,
            const Color(0xFF2F806E),
          );
          expect(find.byIcon(Icons.schedule_rounded), findsNothing);
        }
        expect(find.descendant(of: sheet, matching: quantity), expectedStepper);
        await tester.tap(find.byKey(const Key('product-options-sheet-close')));
        await tester.pumpAndSettle();

        expect(availability, expectedNotice);
        expect(quantity, expectedStepper);
        if (showAvailability) {
          expect(
            tester.widget<Text>(availability).data,
            'Available to order: 2',
          );
          expect(
            tester.widget<Text>(availability).style?.color,
            const Color(0xFF2F806E),
          );
          expect(find.byIcon(Icons.schedule_rounded), findsNothing);
        }
        await tester.tap(find.byKey(const Key('product-option-pa_color-red')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('product-option-pa_size-s')));
        await tester.pumpAndSettle();
        expect(availability, expectedNotice);
        if (showAvailability) {
          expect(
            tester.widget<Text>(availability).data,
            'Available to order: 8',
          );
        }
      },
    );
  }

  testWidgets('quantity below options and variant EAN use the selected item', (
    tester,
  ) async {
    _useTallSurface(tester);
    final product = CatalogProduct(
      id: 88,
      name: 'Baby set',
      slug: 'baby',
      type: 'variable',
      prices: testMoney,
      ean: '22060',
      sku: '22060',
      isPurchasable: true,
      isInStock: true,
      maxPurchaseQuantity: 13,
      attributes: variableProduct.attributes,
      variations: testVariations,
    );
    final base = _productLayoutWithQuantity();
    final layout = CmsPageLayout(
      page: base.page,
      header: base.header,
      footer: CmsPageComponent(
        id: base.footer.id,
        type: base.footer.type,
        enabled: true,
        settings: {...base.footer.settings, 'show_quantity': true},
      ),
      elements: [
        for (final element in base.elements)
          CmsPageComponent(
            id: element.id,
            type: element.type,
            enabled: element.enabled,
            settings: {
              ...element.settings,
              if (element.type == 'variations') 'show_quantity': true,
              if (element.type == 'product_summary') 'show_ean': true,
            },
          ),
      ],
    );
    ProductPurchaseSelection? captured;
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: product.id,
          repository: ProductFakeCatalogRepository(
            product: product,
            variations: [
              for (final variant in testVariations)
                CatalogVariation(
                  id: variant.id,
                  attributes: variant.attributes,
                  // Red/medium has stock, but its available count is unknown.
                  isInStock: variant.id == 102 || variant.isInStock,
                  ean: variant.id == 103 ? '0012345678905' : '',
                  soldIndividually: variant.id == 101,
                  maxPurchaseQuantity: variant.id == 103 ? 2 : null,
                ),
            ],
          ),
          onAddToCart: (selection) async {
            captured = selection;
          },
        ),
        productLayout: layout,
      ),
    );
    await tester.pumpAndSettle();

    final increment = find.byKey(const Key('quantity-increment'));
    final quantity = find.byKey(const Key('product-quantity'));
    final availability = find.byKey(
      const Key('selected-variation-available-quantity'),
    );
    final sizeOption = find.byKey(const Key('product-option-pa_size-m'));
    expect(quantity, findsOneWidget);
    expect(
      tester.getTopLeft(quantity).dy,
      greaterThan(tester.getBottomLeft(sizeOption).dy),
    );
    expect(find.text('Barcode: 22060'), findsOneWidget);
    expect(availability, findsNothing);
    expect(tester.widget<IconButton>(increment).onPressed, isNull);

    await tester.tap(find.byKey(const Key('product-option-pa_color-blue')));
    await tester.pumpAndSettle();
    await tester.tap(sizeOption);
    await tester.pumpAndSettle();
    expect(find.text('EAN: 0012345678905'), findsOneWidget);
    expect(tester.widget<Text>(availability).data, 'Available to order: 2');
    expect(find.byIcon(Icons.schedule_rounded), findsNothing);
    expect(
      tester.widget<Text>(availability).style?.color,
      Theme.of(tester.element(availability)).colorScheme.error,
    );
    expect(
      tester.getTopLeft(availability).dy,
      greaterThan(tester.getBottomLeft(sizeOption).dy),
    );
    expect(
      tester.getBottomLeft(availability).dy,
      lessThan(tester.getTopLeft(quantity).dy),
    );

    await tester.tap(increment);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(quantity).data, '2');
    expect(tester.widget<IconButton>(increment).onPressed, isNull);
    await tester.tap(find.byKey(const Key('add-to-cart-button')));
    await tester.pumpAndSettle();
    expect(captured?.variationId, 103);
    expect(captured?.quantity, 2);

    await tester.tap(find.byKey(const Key('product-option-pa_color-red')));
    await tester.pumpAndSettle();
    expect(availability, findsNothing);
    await tester.tap(sizeOption);
    await tester.pumpAndSettle();
    expect(availability, findsNothing);
    expect(tester.widget<IconButton>(increment).onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('product-option-pa_size-s')));
    await tester.pumpAndSettle();
    expect(find.text('Product barcode: 22060'), findsOneWidget);
    expect(tester.widget<Text>(availability).data, 'Available to order: 1');
    expect(tester.widget<Text>(quantity).data, '1');
    expect(tester.widget<IconButton>(increment).onPressed, isNull);

    await tester.tap(find.byKey(const Key('product-option-pa_color-blue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-to-cart-button')));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const Key('product-options-sheet'));
    await tester.tap(find.descendant(of: sheet, matching: sizeOption));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.descendant(of: sheet, matching: availability))
          .data,
      'Available to order: 2',
    );
    await tester.tap(find.descendant(of: sheet, matching: increment));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('product-options-sheet-add')));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(captured?.variationId, 103);
    expect(captured?.quantity, 2);
  });

  testWidgets(
    'keeps an unavailable size visible and disabled in the dropdown',
    (tester) async {
      _useTallSurface(tester);
      final base = CmsPageLayout.fallback('product');
      final layout = CmsPageLayout(
        page: base.page,
        header: base.header,
        footer: base.footer,
        elements: [
          for (final element in base.elements)
            if (element.id == 'variations')
              CmsPageComponent(
                id: element.id,
                type: element.type,
                enabled: element.enabled,
                settings: {...element.settings, 'style': 'dropdown'},
              )
            else
              element,
        ],
      );
      await tester.pumpWidget(
        _testApp(
          ProductDetailScreen(
            productId: variableProduct.id,
            repository: ProductFakeCatalogRepository(
              product: variableProduct,
              variations: testVariations,
            ),
          ),
          productLayout: layout,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('product-option-dropdown-pa_color')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Red').last);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('product-option-dropdown-pa_size')),
      );
      await tester.pumpAndSettle();

      final medium = find.ancestor(
        of: find.text('Medium'),
        matching: find.byType(DropdownMenuItem<String>),
      );
      expect(
        tester.widget<DropdownMenuItem<String>>(medium.last).enabled,
        isFalse,
      );
      expect(
        find.descendant(
          of: medium.last,
          matching: find.byType(UnavailableProductOption),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('requires a valid variation then exposes its price to the UI', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    ProductPurchaseSelection? captured;
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: variableProduct.id,
          repository: ProductFakeCatalogRepository(
            product: variableProduct,
            variations: testVariations,
          ),
          onAddToCart: (ProductPurchaseSelection selection) async {
            captured = selection;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('add-to-cart-disabled-reason')), findsNothing);
    final FilledButton initialButton = tester.widget<FilledButton>(
      find.byKey(const Key('add-to-cart-button')),
    );
    expect(initialButton.onPressed, isNotNull);
    expect(
      initialButton.style?.backgroundColor?.resolve(<WidgetState>{}),
      const Color(0xFF1D1D1D).withValues(alpha: 0.48),
    );
    expect(find.text('Choose the product options first.'), findsNothing);
    expect(find.text('اختر خيارات المنتج أولًا.'), findsNothing);

    await tester.tap(find.byKey(const Key('product-option-pa_color-red')));
    await tester.pumpAndSettle();
    final medium = find.byKey(const Key('product-option-pa_size-m'));
    expect(tester.widget<ChoiceChip>(medium).onSelected, isNull);
    expect(
      find.ancestor(
        of: medium,
        matching: find.byType(UnavailableProductOption),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('add-to-cart-button')));
    await tester.pumpAndSettle();

    final Finder optionsSheet = find.byKey(const Key('product-options-sheet'));
    expect(optionsSheet, findsOneWidget);
    expect(find.text('Choose product options'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: optionsSheet,
        matching: find.byKey(const Key('product-option-pa_color-blue')),
      ),
    );
    await tester.pump();
    final sheetMedium = find.descendant(of: optionsSheet, matching: medium);
    expect(tester.widget<ChoiceChip>(sheetMedium).onSelected, isNotNull);
    expect(
      find.ancestor(
        of: sheetMedium,
        matching: find.byType(UnavailableProductOption),
      ),
      findsNothing,
    );
    await tester.tap(sheetMedium);
    await tester.pumpAndSettle();

    expect(find.text(r'$69.99'), findsOneWidget);
    final FilledButton selectedButton = tester.widget<FilledButton>(
      find.byKey(const Key('add-to-cart-button')),
    );
    expect(
      selectedButton.style?.backgroundColor?.resolve(<WidgetState>{}),
      const Color(0xFF1D1D1D),
    );
    expect(find.byKey(const Key('add-to-cart-disabled-reason')), findsNothing);
    expect(find.byKey(const Key('add-to-cart-error')), findsNothing);
    final FilledButton sheetButton = tester.widget<FilledButton>(
      find.byKey(const Key('product-options-sheet-add')),
    );
    expect(sheetButton.onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('product-options-sheet-add')));
    await tester.pumpAndSettle();
    expect(optionsSheet, findsNothing);
    expect(captured?.variationId, 103);
  });

  testWidgets('adds directly when product options were already selected', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    ProductPurchaseSelection? captured;
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: variableProduct.id,
          repository: ProductFakeCatalogRepository(
            product: variableProduct,
            variations: testVariations,
          ),
          onAddToCart: (ProductPurchaseSelection selection) async {
            captured = selection;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('product-option-pa_color-blue')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('product-option-pa_size-m')));
    await tester.pump();
    expect(find.text('Size'), findsOneWidget);
    expect(find.text('Size   Medium'), findsNothing);
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const Key('product-option-pa_size-m')))
          .selected,
      isTrue,
    );
    expect(find.text('Color   Blue'), findsWidgets);
    expect(find.text('Color   blue'), findsNothing);
    await tester.tap(find.byKey(const Key('add-to-cart-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('product-options-sheet')), findsNothing);
    expect(captured?.variationId, 103);
  });

  testWidgets('shows a retryable load error', (WidgetTester tester) async {
    _useTallSurface(tester);
    final ProductFakeCatalogRepository repository =
        ProductFakeCatalogRepository(
          productError: const CatalogRepositoryException(
            kind: StoreApiFailureKind.connection,
            message: 'Store is offline.',
          ),
        );
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Store is offline.'), findsOneWidget);
    repository.productError = null;
    await tester.tap(find.byKey(const Key('product-retry-button')));
    await tester.pumpAndSettle();
    expect(find.text('Everyday Dress'), findsWidgets);
  });

  testWidgets('keeps the product layout usable in RTL', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          builder: (BuildContext context, Widget? child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
          home: ProductDetailScreen(
            productId: simpleProduct.id,
            repository: ProductFakeCatalogRepository(),
            isWishlisted: (int productId) async => false,
            onWishlistToggle: (product) async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final BuildContext productContext = tester.element(
      find.byKey(const Key('product-detail-scroll')),
    );
    expect(Directionality.of(productContext), TextDirection.rtl);
    expect(find.byKey(const Key('add-to-cart-button')), findsOneWidget);
    final Finder heart = find.byKey(const Key('product-wishlist-button'));
    expect(heart, findsOneWidget);
    expect(tester.widget<IconButton>(heart).onPressed, isNotNull);
  });

  testWidgets('shows product footer action text in Arabic', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: ProductFakeCatalogRepository(),
          onAddToCart: (ProductPurchaseSelection selection) async {},
          onShareRequested: (_) {},
          onWishlistToggle: (_) async => true,
        ),
        locale: const Locale('ar'),
        productLayout: _liveStyleProductLayout(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مشاركة'), findsOneWidget);
    expect(find.text('المفضلة'), findsOneWidget);
    expect(find.text('أضف إلى السلة'), findsOneWidget);
    expect(find.text('Share'), findsNothing);
    expect(find.text('Like'), findsNothing);
    expect(find.text('Add to bag'), findsNothing);
    expect(
      tester
          .widget<SizedBox>(find.byKey(const Key('product-footer-size')))
          .height,
      84,
    );
    final Size footerSize = tester.getSize(
      find.byKey(const Key('product-footer-size')),
    );
    final Size addToCartSize = tester.getSize(
      find.byKey(const Key('product-add-to-cart-size')),
    );
    expect(addToCartSize.height, 48);
    expect(addToCartSize.width, closeTo(footerSize.width / 3 - 8, 0.1));
    final FilledButton addToCartButton = tester.widget<FilledButton>(
      find.byKey(const Key('add-to-cart-button')),
    );
    expect(
      addToCartButton.style?.backgroundColor?.resolve(<WidgetState>{}),
      Colors.transparent,
    );
    final OutlinedBorder? addToCartShape = addToCartButton.style?.shape
        ?.resolve(<WidgetState>{});
    expect(addToCartShape, isA<RoundedRectangleBorder>());
    expect(
      (addToCartShape! as RoundedRectangleBorder).borderRadius,
      BorderRadius.circular(24),
    );
    final SizedBox shareBox = tester.widget<SizedBox>(
      find.byKey(const Key('product-footer-icon-box-share')),
    );
    final SizedBox likeBox = tester.widget<SizedBox>(
      find.byKey(const Key('product-footer-icon-box-like')),
    );
    expect(shareBox.width, 28);
    expect(shareBox.height, 28);
    expect(likeBox.width, shareBox.width);
    expect(likeBox.height, shareBox.height);
    expect(
      tester
          .widget<SizedBox>(
            find.byKey(const Key('product-footer-icon-label-gap-share')),
          )
          .height,
      9,
    );
    expect(
      tester
          .getCenter(find.byKey(const Key('product-footer-icon-box-share')))
          .dy,
      tester
          .getCenter(find.byKey(const Key('product-footer-icon-box-like')))
          .dy,
    );
  });

  for (final locale in ['ar', 'en']) {
    for (final width in [320.0, 390.0]) {
      testWidgets(
        'footer honors equal columns and inset at $width in $locale',
        (tester) async {
          tester.view.physicalSize = Size(width, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            _testApp(
              ProductDetailScreen(
                productId: simpleProduct.id,
                repository: ProductFakeCatalogRepository(),
                onAddToCart: (_) async {},
              ),
              locale: Locale(locale),
              productLayout: _liveStyleProductLayout(
                layoutJson: {
                  'rows': [
                    {
                      'columns': [
                        {
                          'width': 33.33,
                          'items': ['share'],
                        },
                        {
                          'width': 33.33,
                          'items': ['like'],
                        },
                        {
                          'width': 33.34,
                          'items': ['add_to_cart'],
                        },
                      ],
                    },
                  ],
                },
                footerSettings: {'icon_label_gap': 2, 'show_button_icon': true},
              ),
            ),
          );
          await tester.pumpAndSettle();
          final share = tester.getRect(
            find.byKey(const Key('product-footer-column-share')),
          );
          final like = tester.getRect(
            find.byKey(const Key('product-footer-column-like')),
          );
          final buy = tester.getRect(
            find.byKey(const Key('product-footer-column-add_to_cart')),
          );
          final button = tester.getRect(
            find.byKey(const Key('product-add-to-cart-size')),
          );
          expect(share.width, closeTo(like.width, .1));
          expect(share.width, closeTo(buy.width, .1));
          expect(button.left - buy.left, closeTo(4, .1));
          expect(buy.right - button.right, closeTo(4, .1));
          expect(button.center.dy, closeTo(buy.center.dy, .1));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'product footer keeps two rows and an empty column without losing purchase action',
    (tester) async {
      _useTallSurface(tester);
      ProductPurchaseSelection? captured;
      await tester.pumpWidget(
        _testApp(
          ProductDetailScreen(
            productId: simpleProduct.id,
            repository: ProductFakeCatalogRepository(),
            onAddToCart: (selection) async {
              captured = selection;
            },
          ),
          productLayout: _liveStyleProductLayout(
            layoutJson: {
              'rows': [
                {
                  'columns': [
                    {'width': 25, 'items': []},
                    {
                      'width': 75,
                      'items': ['share', 'like'],
                    },
                  ],
                },
                {
                  'columns': [
                    {
                      'width': 100,
                      'items': ['add_to_cart'],
                    },
                  ],
                },
              ],
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final share = tester.getRect(
        find.byKey(const Key('product-footer-column-share')),
      );
      final like = tester.getRect(
        find.byKey(const Key('product-footer-column-like')),
      );
      final buy = tester.getRect(
        find.byKey(const Key('product-footer-column-add_to_cart')),
      );
      expect(share.top, like.top);
      expect(buy.top, greaterThanOrEqualTo(share.bottom));
      expect(share.width / buy.width, closeTo(.375, .01));
      final button = tester.getRect(
        find.byKey(const Key('product-add-to-cart-size')),
      );
      expect(button.width / buy.width, closeTo(.60, .01));
      await tester.tap(find.byKey(const Key('add-to-cart-button')));
      await tester.pumpAndSettle();
      expect(captured?.quantity, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'product purchase button is vertically centered without adding footer height',
    (tester) async {
      _useTallSurface(tester);
      await tester.pumpWidget(
        _testApp(
          ProductDetailScreen(
            productId: simpleProduct.id,
            repository: ProductFakeCatalogRepository(),
            onAddToCart: (selection) async {},
          ),
          productLayout: _liveStyleProductLayout(
            footerSettings: {
              'height': 50,
              'button_height': 45.59,
              'icon_size': 22,
              'font_size': 11,
              'icon_label_gap': 0,
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.byKey(const Key('product-footer-size'));
      final footer = find
          .ancestor(of: row, matching: find.byType(Material))
          .first;
      final button = find.byKey(const Key('product-add-to-cart-size'));
      expect(tester.getSize(footer).height, tester.getSize(row).height + 6);
      expect(
        tester.getCenter(button).dy,
        closeTo(tester.getCenter(footer).dy, .01),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('centers the configured button width inside its footer column', (
    WidgetTester tester,
  ) async {
    _useTallSurface(tester);
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: ProductFakeCatalogRepository(),
          onAddToCart: (ProductPurchaseSelection selection) async {},
        ),
        productLayout: _liveStyleProductLayout(
          layoutJson: <String, dynamic>{
            'rows': <Map<String, dynamic>>[
              <String, dynamic>{
                'columns': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'width': 30,
                    'items': <String>['share', 'like'],
                  },
                  <String, dynamic>{
                    'width': 70,
                    'items': <String>['add_to_cart'],
                  },
                ],
              },
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Size footerSize = tester.getSize(
      find.byKey(const Key('product-footer-size')),
    );
    final Size addToCartColumn = tester.getSize(
      find.byKey(const Key('product-footer-column-add_to_cart')),
    );
    final Size addToCartButton = tester.getSize(
      find.byKey(const Key('product-add-to-cart-size')),
    );

    expect(addToCartColumn.width / footerSize.width, closeTo(0.70, 0.01));
    expect(addToCartButton.width / footerSize.width, closeTo(0.60, 0.01));
    expect(
      tester.getCenter(find.byKey(const Key('product-add-to-cart-size'))).dx,
      closeTo(
        tester
            .getCenter(
              find.byKey(const Key('product-footer-column-add_to_cart')),
            )
            .dx,
        0.5,
      ),
    );
  });
  testWidgets('variable product preserves outline and soft button styles', (
    tester,
  ) async {
    _useTallSurface(tester);
    for (final style in ['outline', 'soft']) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        _testApp(
          ProductDetailScreen(
            key: ValueKey(style),
            productId: variableProduct.id,
            repository: ProductFakeCatalogRepository(
              product: variableProduct,
              variations: testVariations,
            ),
            onAddToCart: (selection) async {},
          ),
          productLayout: _liveStyleProductLayout(
            footerSettings: {'button_style': style, 'button_color': '#123456'},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final button = tester.widget<FilledButton>(
        find.byKey(const Key('add-to-cart-button')),
      );
      final color = button.style!.backgroundColor!.resolve({})!;
      expect(color.a, closeTo(style == 'outline' ? 0 : 0.14 * 0.48, 0.01));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('footer quantity changes the actual purchase selection', (
    tester,
  ) async {
    _useTallSurface(tester);
    ProductPurchaseSelection? purchased;
    await tester.pumpWidget(
      _testApp(
        ProductDetailScreen(
          productId: simpleProduct.id,
          repository: ProductFakeCatalogRepository(),
          onAddToCart: (selection) async {
            purchased = selection;
          },
        ),
        productLayout: _liveStyleProductLayout(
          footerSettings: {'show_price': true, 'show_quantity': true},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product-footer-price')), findsOneWidget);
    await tester.tap(find.byKey(const Key('quantity-increment')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-to-cart-button')));
    await tester.pumpAndSettle();
    expect(purchased?.quantity, 2);
    expect(tester.takeException(), isNull);
  });
}

Widget _testApp(Widget home, {Locale? locale, CmsPageLayout? productLayout}) {
  return ProviderScope(
    overrides: [
      // Keep screen tests independent of live store appearance on Android.
      cmsPageLayoutProvider('product').overrideWithValue(
        AsyncData(productLayout ?? CmsPageLayout.fallback('product')),
      ),
      // Recommendations also read the catalog's shared card style. The
      // platform matrix intentionally supplies no merchant design bundle.
      cmsPageLayoutProvider(
        'catalog',
      ).overrideWithValue(AsyncData(CmsPageLayout.fallback('catalog'))),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(useMaterial3: true),
      home: home,
    ),
  );
}

class _PendingImageRepository extends ProductFakeCatalogRepository
    implements CatalogProductImagePreviewSource {
  Completer<CatalogProduct> pending = Completer<CatalogProduct>();
  bool imagesAvailable = true;
  int imageCount = 1;
  @override
  List<CatalogImage> cachedProductImages(int productId) => imagesAvailable
      ? [
          CatalogImage(
            source: Uri.parse('https://example.com/original-$productId.png'),
            cardVariant: Uri.parse('https://example.com/card-$productId.png'),
            compactVariant: Uri.parse(
              'https://example.com/compact-$productId.png',
            ),
          ),
          if (imageCount > 1)
            CatalogImage(
              source: Uri.parse('https://example.com/second-$productId.png'),
            ),
        ]
      : [];
  @override
  Future<CatalogProduct> getProduct(int productId) {
    productCalls++;
    return pending.future;
  }
}

CmsPageLayout _withPresentation(Map<String, Map<String, Object>> settings) {
  final base = CmsPageLayout.fallback('product');
  return CmsPageLayout(
    page: base.page,
    header: base.header,
    footer: base.footer,
    elements: [
      for (final element in base.elements)
        CmsPageComponent(
          id: element.id,
          type: element.type,
          enabled: element.enabled,
          settings: {...element.settings, ...?settings[element.id]},
        ),
    ],
  );
}

CmsPageLayout _liveStyleProductLayout({
  Map<String, dynamic>? layoutJson,
  Map<String, dynamic> footerSettings = const {},
}) {
  final CmsPageLayout fallback = CmsPageLayout.fallback('product');
  return CmsPageLayout(
    page: fallback.page,
    header: fallback.header,
    elements: fallback.elements,
    footer: CmsPageComponent(
      id: fallback.footer.id,
      type: fallback.footer.type,
      enabled: true,
      settings: <String, dynamic>{
        ...fallback.footer.settings,
        'style': 'product_action',
        'share_label': 'Share',
        'like_label': 'Like',
        'add_to_cart_label': 'Add to bag',
        'button_width_percent': 60,
        'button_height': 48,
        'button_style': 'outline',
        'button_shape': 'pill',
        'button_border_color': '#2F806E',
        'button_border_width': 2,
        'icon_label_gap': 9,
        'layout_json': ?layoutJson,
        ...footerSettings,
      },
    ),
  );
}

CmsPageLayout _productLayoutWithQuantity({
  bool quantityEnabled = true,
  bool footerEnabled = true,
  Map<String, dynamic> variationSettings = const {},
}) {
  final CmsPageLayout fallback = CmsPageLayout.fallback('product');
  return CmsPageLayout(
    page: fallback.page,
    header: fallback.header,
    elements: fallback.elements
        .map(
          (CmsPageComponent element) => switch (element.id) {
            'purchase_bar' => CmsPageComponent(
              id: element.id,
              type: element.type,
              enabled: quantityEnabled,
              settings: {...element.settings, 'show_quantity': true},
            ),
            'variations' => CmsPageComponent(
              id: element.id,
              type: element.type,
              enabled: element.enabled,
              settings: {...element.settings, ...variationSettings},
            ),
            _ => element,
          },
        )
        .toList(growable: false),
    footer: CmsPageComponent(
      id: fallback.footer.id,
      type: fallback.footer.type,
      enabled: footerEnabled,
      settings: fallback.footer.settings,
    ),
  );
}

void _useTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
