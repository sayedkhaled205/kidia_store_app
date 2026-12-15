import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/product/presentation/product_size_chart.dart';

Future<void> _showChart(
  WidgetTester tester,
  String product,
  List<String> columns, {
  String language = 'en',
  int sizeCount = 1,
  EdgeInsets insets = EdgeInsets.zero,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(language),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(padding: insets, viewPadding: insets),
        child: child!,
      ),
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: ProductSizeChart(
        settings: CmsPageLayout.fallback(
          'size_chart',
        ).element('size_chart_content'),
        productName: product,
        chart: CatalogSizeChart(
          columns: columns,
          rows: [
            for (var r = 0; r < sizeCount; r++)
              (
                size: '${r + 4}Y',
                values: List.generate(
                  columns.length,
                  (i) => '${32 + r * 10 + i}',
                ),
              ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _marker(int number) => find.byKey(Key('size-marker-$number'));

void _expectLabel(int number, String label) {
  expect(
    find.descendant(of: _marker(number), matching: find.text(label)),
    findsOneWidget,
  );
}

void main() {
  const pants = ['Waist circumference', 'Rise', 'Total length'];
  const set = [
    'Shoulder width',
    'Chest width',
    'Sleeve length',
    'T-shirt length',
    'Waist width',
    'Pants length',
  ];
  for (final phone in [
    const Size(320, 640),
    const Size(360, 740),
    const Size(390, 844),
  ]) {
    for (final language in ['en', 'ar']) {
      testWidgets('No vertical scrolling for 1–6 sizes on $phone in $language', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(phone);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const safe = EdgeInsets.only(top: 32, bottom: 24);
        final ar = language == 'ar';
        final name = ar
            ? 'بنطلون جينز بيبي أولادي بوسط مطاطي مريح وجيوب جانبية'
            : 'Baby boys denim pants with an adjustable waistband and side pockets';

        void visible(Finder finder) {
          expect(finder, findsOneWidget);
          final rect = tester.getRect(finder);
          expect(rect.isEmpty, isFalse, reason: '$finder');
          expect(
            rect.top,
            greaterThanOrEqualTo(safe.top - .1),
            reason: '$finder',
          );
          expect(
            rect.bottom,
            lessThanOrEqualTo(phone.height - safe.bottom + .1),
            reason: '$finder',
          );
          expect(rect.left, greaterThanOrEqualTo(-.1), reason: '$finder');
          expect(
            rect.right,
            lessThanOrEqualTo(phone.width + .1),
            reason: '$finder',
          );
        }

        for (final (rows, columns) in [
          for (var i = 1; i <= 6; i++) (i, pants),
          (6, set),
        ]) {
          final outfit = columns == set;
          final title = outfit
              ? (ar ? 'طقم قطعتين' : 'Two-piece outfit')
              : name;
          await _showChart(
            tester,
            title,
            columns,
            language: language,
            sizeCount: rows,
            insets: safe,
          );
          expect(tester.takeException(), isNull);
          visible(find.text(title));
          visible(find.text(ar ? 'طريقة القياس' : 'How to measure'));
          visible(find.byKey(const Key('size-diagram-pants')));
          if (outfit) visible(find.byKey(const Key('size-diagram-tshirt')));
          visible(find.byKey(const Key('size-chart-guide')));
          visible(
            find.text(
              ar
                  ? 'اختر المقاس المناسب لك'
                  : 'Choose the size that fits you best.',
            ),
          );
          final pane = find.byKey(const Key('size-chart-measurements'));
          final pinned = find.byKey(const Key('size-chart-sizes'));
          final origin = tester.getTopLeft(pinned);
          for (int c = 0; c < columns.length; c++) {
            visible(_marker(c + 1));
          }
          for (int r = 0; r < rows; r++) {
            visible(find.text('${r + 4}Y'));
            visible(find.text('${32 + 10 * r}'));
          }
          final positions = tester
              .stateList<ScrollableState>(find.byType(Scrollable))
              .map((state) => state.position)
              .toList();
          for (final position in positions) {
            if (position.axis == Axis.vertical || !outfit) {
              expect(position.maxScrollExtent, closeTo(0, .01));
            }
          }
          if (outfit) {
            final horizontal = positions.singleWhere(
              (p) => p.axis == Axis.horizontal,
            );
            expect(horizontal.maxScrollExtent, greaterThan(0));
            expect(find.byIcon(Icons.swap_horiz_rounded), findsOneWidget);
            final first = tester.getCenter(find.text('32'));
            final next = tester.getCenter(find.text('33'));
            expect((first.dx - next.dx).abs(), greaterThanOrEqualTo(78));
            final tableStart = tester.getTopLeft(pane);
            await tester.drag(pane, Offset(ar ? 600 : -600, 0));
            await tester.pumpAndSettle();
            expect(horizontal.pixels, closeTo(horizontal.maxScrollExtent, .01));
            expect(tester.getTopLeft(pinned), origin);
            expect(tester.getTopLeft(pane), tableStart);
            visible(find.text(ar ? 'طول البنطلون (سم)' : 'Pants length (cm)'));
            for (int r = 0; r < rows; r++) {
              visible(find.text('${37 + 10 * r}'));
            }
            expect(tester.takeException(), isNull);
          }
        }
      });
    }
  }

  testWidgets('Seven sizes keep the complete guide reachable by scrolling', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _showChart(tester, 'Denim pants', pants, sizeCount: 7);
    expect(
      tester
          .stateList<ScrollableState>(find.byType(Scrollable))
          .any((state) => state.position.maxScrollExtent > 0),
      isTrue,
    );
    await tester.ensureVisible(_marker(3));
    await tester.pumpAndSettle();
    expect(find.text('Total length').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pants guide below the table follows the app language', (
    tester,
  ) async {
    const columns = ['محيط الوسط', 'Rise', 'الطول الكلي'];
    for (final arabic in [false, true]) {
      await _showChart(
        tester,
        'بنطلون جينز',
        columns,
        language: arabic ? 'ar' : 'en',
      );
      final guide = find.byKey(const Key('size-chart-guide'));
      final table = find.byKey(const Key('size-chart-table'));
      expect(
        tester.getRect(guide).top,
        greaterThanOrEqualTo(tester.getRect(table).bottom),
      );
      expect(find.byKey(const Key('size-diagram-pants')), findsOneWidget);
      expect(
        find.text(arabic ? 'طريقة القياس' : 'How to measure'),
        findsOneWidget,
      );
      _expectLabel(1, arabic ? 'محيط الوسط' : 'Waist circumference');
      _expectLabel(2, arabic ? 'طول الحجر' : 'Rise');
      _expectLabel(3, arabic ? 'الطول الكلي' : 'Total length');

      // Both the label and its explanation should use the current language.
      final letters = RegExp(arabic ? '[ء-ي]' : '[A-Za-z]');
      expect(
        find.descendant(of: _marker(2), matching: find.textContaining(letters)),
        findsNWidgets(2),
      );
    }
  });

  const upper = ['عرض الكتف', 'عرض الصدر', 'طول الكم', 'الطول الكلي'];
  for (final (name, columns, diagram) in [
    ('Cotton T-shirt', upper, 'tshirt'),
    ('جاكيت شتوي', upper, 'jacket'),
    (
      'سالوبيت',
      ['عرض الصدر', 'عرض الكتف', 'طول الكم', 'الطول الكلي'],
      'romper',
    ),
    (
      'فستان',
      ['عرض الكتف', 'عرض الصدر', 'عرض الخصر', 'طول الكم', 'الطول الكلي'],
      'dress',
    ),
    ('بنطلون', ['عرض الخصر', 'الطول الكلي'], 'pants'),
  ]) {
    testWidgets('$name uses the $diagram illustration', (tester) async {
      await _showChart(tester, name, columns);
      expect(find.byKey(Key('size-diagram-$diagram')), findsOneWidget);
      _expectLabel(columns.length, 'Total length');
    });
  }

  testWidgets(
    'both pieces and the last instruction are reachable at large text sizes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 570));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _showChart(tester, 'طقم قطعتين', [
        'عرض الكتف',
        'عرض الصدر',
        'طول الكم',
        'طول التيشيرت',
        'عرض الخصر',
        'طول البنطلون',
      ], language: 'ar');
      expect(find.byKey(const Key('size-diagram-tshirt')), findsOneWidget);
      expect(find.byKey(const Key('size-diagram-pants')), findsOneWidget);
      _expectLabel(4, 'طول التيشيرت');
      _expectLabel(6, 'طول البنطلون');
      await tester.ensureVisible(_marker(6));
      await tester.pumpAndSettle();
      expect(find.text('طول البنطلون').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'edited columns keep their numbers and custom columns stay in the table only',
    (tester) async {
      await _showChart(tester, 'T-shirt', ['Chest width', 'Sleeve length']);
      _expectLabel(1, 'Chest width');
      _expectLabel(2, 'Sleeve length');
      await _showChart(tester, 'T-shirt', [
        'Sleeve length',
        'Pocket depth',
        'Chest width',
      ]);
      _expectLabel(1, 'Sleeve length');
      expect(find.text('Pocket depth (cm)'), findsOneWidget);
      expect(_marker(2), findsNothing);
      _expectLabel(3, 'Chest width');

      await _showChart(tester, 'T-shirt', ['Pocket depth']);
      expect(find.text('Pocket depth (cm)'), findsOneWidget);
      expect(find.byKey(const Key('size-chart-guide')), findsNothing);
    },
  );
}
