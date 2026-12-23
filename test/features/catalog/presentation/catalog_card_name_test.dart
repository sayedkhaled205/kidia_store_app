import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_grid.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card_data.dart';

const _arabic = 'جاكيت فرو مبطن اطفالي الوان';

Future<void> _pumpGrid(
  WidgetTester tester, {
  required String name,
  double width = 320,
  double scale = 1,
  bool arabic = false,
  VoidCallback? onTap,
}) async {
  final product = StoreProductCardData(
    id: 1,
    name: name,
    images: const [],
    currentPrice: '375 EGP',
    regularPrice: '',
    isDiscounted: false,
    isInStock: true,
    isOnSale: false,
    averageRating: 0,
    reviewCount: 0,
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(fontFamily: arabic ? 'Noto Sans Arabic' : 'Poppins'),
      locale: Locale(arabic ? 'ar' : 'en'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: SizedBox(
          width: width,
          child: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: CustomScrollView(
              slivers: [
                CatalogProductGrid(
                  items: [product],
                  onTap: (_) => onTap,
                  settings: const CmsPageComponent(
                    id: 'product_grid',
                    type: 'product_grid',
                    enabled: true,
                    settings: {'columns': 2, 'quick_add_enabled': false},
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final arabic = FontLoader('Noto Sans Arabic')
      ..addFont(rootBundle.load('assets/fonts/NotoSansArabic-Variable.ttf'));
    final english = FontLoader('Poppins')
      ..addFont(rootBundle.load('assets/fonts/Poppins-Bold.ttf'));
    await arabic.load();
    await english.load();
  });

  testWidgets('Arabic title shows only the complete words that fit the card', (
    tester,
  ) async {
    var tapped = false;
    await _pumpGrid(
      tester,
      name: _arabic,
      arabic: true,
      onTap: () => tapped = true,
    );
    final title = find.text('جاكيت فرو مبطن');
    expect(title, findsOneWidget);
    expect(tester.widget<Text>(title).maxLines, 1);
    expect(find.bySemanticsLabel(RegExp(_arabic)), findsOneWidget);
    final card = tester.widget<StoreProductCard>(find.byType(StoreProductCard));
    expect(card.product.name, _arabic);
    await tester.tap(title);
    expect(tapped, isTrue);

    await _pumpGrid(tester, name: _arabic, width: 390, arabic: true);
    expect(find.text('جاكيت فرو مبطن اطفالي'), findsOneWidget);
    await _pumpGrid(tester, name: _arabic, width: 600, arabic: true);
    expect(find.text(_arabic), findsOneWidget);
  });

  for (final arabic in [false, true]) {
    testWidgets('Mixed titles follow the name in an Arabic UI = $arabic', (
      tester,
    ) async {
      for (final name in [
        'طقم lovely bear بيبي',
        'طقم be happy قطيفة بيبي',
        '(4) طقم lovely bear بيبي',
      ]) {
        await _pumpGrid(tester, name: name, arabic: arabic, width: 760);
        final title = find.text(name);
        expect(tester.widget<Text>(title).textDirection, TextDirection.rtl);
        final paragraph = tester.renderObject<RenderParagraph>(title);
        double x(String word) {
          final start = name.indexOf(word);
          return paragraph
              .getBoxesForSelection(
                TextSelection(
                  baseOffset: start,
                  extentOffset: start + word.length,
                ),
              )
              .first
              .left;
        }

        expect(x('طقم'), greaterThan(x('بيبي')));
        if (name.contains('lovely')) {
          expect(x('lovely'), lessThan(x('bear')));
          expect(x('bear'), lessThan(x('طقم')));
          expect(x('lovely'), greaterThan(x('بيبي')));
        } else {
          expect(x('be'), lessThan(x('happy')));
        }
      }
      const english = 'Lovely Bear بيبي';
      await _pumpGrid(tester, name: english, arabic: arabic, width: 760);
      expect(
        tester.widget<Text>(find.text(english)).textDirection,
        TextDirection.ltr,
      );
    });
  }

  testWidgets('English title respects line breaks, hyphens and text scaling', (
    tester,
  ) async {
    const name = '  Kids\ncoat   XS-ExtraLong jacket ';
    await _pumpGrid(tester, name: name);
    expect(find.text('Kids coat'), findsOneWidget);
    await _pumpGrid(tester, name: name, scale: 2);
    expect(find.text('Kids'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an oversized first word scales down without clipping', (
    tester,
  ) async {
    const first = 'Extra-long-sleeved';
    await _pumpGrid(tester, name: '$first coat', scale: 2);
    final title = find.text(first);
    expect(title, findsOneWidget);
    final bounds = tester.getRect(find.byType(StoreProductCard));
    expect(tester.getTopLeft(title).dx, greaterThanOrEqualTo(bounds.left + 9));
    expect(tester.getTopRight(title).dx, lessThanOrEqualTo(bounds.right - 9));
    expect(tester.takeException(), isNull);
  });
}
