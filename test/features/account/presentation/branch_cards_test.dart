import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/account/data/privacy_page_parser.dart';
import 'package:mobishop_store_app/features/account/presentation/branch_cards.dart';

const _directory = '''
<main><section>
  <h1>Our stores</h1><p>Open daily from 10 am</p>
  <article>
    <p>North branch</p><h2>فرع الشمال</h2>
    <p>48 شارع النور</p>
    <p><strong>الهاتف </strong><a href="tel:+201234567890">01234567890</a></p>
    <div><a href="https://www.google.com/maps?cid=123">Map</a>
    <a href="tel:+201234567890">Call us</a></div>
  </article>
  <article>
    <p>South branch</p><h2>فرع الجنوب</h2>
    <p>شارع الجنوب</p>
    <p><a href="tel:+209876543210">09876543210</a></p>
    <div><a href="https://maps.app.goo.gl/Ab2">Map</a>
    <a href="tel:+209876543210">Call us</a></div>
  </article>
  <p>Please call before visiting</p>
</section></main>
''';

Future<List<Uri>> _open(
  WidgetTester tester, {
  String html = _directory,
  String language = 'ar',
  double scale = 1,
}) async {
  final links = <Uri>[];
  final blocks = parsePrivacyPage(html);
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(language),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ar'), Locale('en')],
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: SizedBox(
            width: 320,
            child: Builder(
              builder: (context) =>
                  buildBranchCards(
                    context,
                    blocks,
                    (uri) async => links.add(uri),
                  ) ??
                  const Text('fallback'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return links;
}

void main() {
  testWidgets('Arabic names, opening hours and per-branch actions', (
    tester,
  ) async {
    final links = await _open(tester);
    expect(find.byType(Card), findsNWidgets(2));
    expect(find.text('Open daily from 10 am'), findsOneWidget);
    expect(find.text('Please call before visiting'), findsOneWidget);
    expect(find.text('فرع الشمال'), findsOneWidget);
    expect(find.text('فرع الجنوب'), findsOneWidget);
    expect(find.text('North branch'), findsNothing);
    expect(find.text('South branch'), findsNothing);
    expect(
      tester.widget<Text>(find.text('الخريطة').first).semanticsLabel,
      'الخريطة فرع الشمال',
    );
    expect(find.text('01234567890'), findsOneWidget);
    expect(find.text('اتصال'), findsNWidgets(2));
    expect(find.text('الخريطة'), findsNWidgets(2));
    expect(find.text('Call us'), findsNothing);
    await tester.tap(find.text('الخريطة').first);
    await tester.ensureVisible(find.text('اتصال').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('اتصال').last);
    expect(links, [
      Uri.parse('https://www.google.com/maps?cid=123'),
      Uri.parse('tel:+209876543210'),
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('English actions stack on a narrow screen with large text', (
    tester,
  ) async {
    await _open(tester, language: 'en', scale: 2);
    expect(find.text('North branch'), findsOneWidget);
    expect(find.text('South branch'), findsOneWidget);
    expect(find.text('فرع الشمال'), findsNothing);
    expect(find.text('فرع الجنوب'), findsNothing);
    expect(find.text('Call'), findsNWidgets(2));
    expect(
      tester.widget<Text>(find.text('Call').first).semanticsLabel,
      'Call North branch',
    );
    final address = tester.widget<SelectableText>(
      find.byWidgetPredicate(
        (w) => w is SelectableText && w.data == '48 شارع النور',
      ),
    );
    expect(address.textDirection, TextDirection.rtl);
    expect(
      tester.getTopLeft(find.text('Call').first).dy,
      greaterThan(tester.getBottomLeft(find.text('Directions').first).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('an untranslated branch keeps its published name', (
    tester,
  ) async {
    await _open(
      tester,
      language: 'en',
      html: _directory.replaceFirst('<p>South branch</p>', ''),
    );
    expect(find.byType(Card), findsNWidgets(2));
    expect(find.text('North branch'), findsOneWidget);
    expect(find.text('فرع الجنوب'), findsOneWidget);
    expect(find.text('فرع الشمال'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a translated heading does not duplicate its matching label', (
    tester,
  ) async {
    await _open(
      tester,
      language: 'en',
      html: _directory.replaceFirst('فرع الشمال', 'North branch'),
    );
    expect(find.byType(Card), findsNWidgets(2));
    expect(find.text('North branch'), findsOneWidget);
    expect(find.text('South branch'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('falls back for an incomplete directory or unrelated link', (
    tester,
  ) async {
    for (final html in [
      '<main><p>Opening soon</p></main>',
      _directory.replaceFirst('https://maps.app.goo.gl/Ab2', '/missing'),
      _directory.replaceFirst('maps.app.goo.gl', 'elsewhere.example'),
    ]) {
      await _open(tester, html: html);
      expect(find.text('fallback'), findsOneWidget);
      expect(find.byType(Card), findsNothing);
    }
  });
}
