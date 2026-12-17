import 'package:mobishop_store_app/features/account/presentation/store_privacy_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/account/data/privacy_page_parser.dart';
import 'package:mobishop_store_app/features/account/data/store_information.dart';

void main() {
  test('only map directions and plain phone numbers are actionable', () {
    for (final link in [
      'https://www.google.com/maps?cid=123',
      'https://www.google.com/maps/search/?api=1&query=Store',
      'https://maps.app.goo.gl/Xw2',
      'tel:+201234567890',
    ]) {
      expect(isBranchContactLink(Uri.parse(link)), isTrue);
    }
    for (final link in [
      'tel:*123%23',
      'http://www.google.com/maps?cid=1',
      'https://www.google.com/url?cid=234',
      'https://www.google.com/maps?cid=2&url=bad',
      'https://maps.app.goo.gl.bad.test/Xw2',
      'https://foo@maps.app.goo.gl/Xw2',
    ]) {
      expect(isBranchContactLink(Uri.parse(link)), isFalse);
    }
  });
  test('localized store copy never replaces another store or new content', () {
    const tagline = 'كيديا ستور : ستور مخصص لكل احتياجات طفلك في مكان واحد';
    String footer(String text) =>
        '<footer><div><h3>من نحن</h3><p>$text</p></div></footer>';
    final origin = Uri.https('kidiastore.com', '/privacy-policy/');
    for (final lang in ['ar', 'en']) {
      final result = parseStoreInformation(footer(tagline), origin, lang);
      expect(result.introduction, hasLength(4));
      expect(
        result.introduction.first.spans.single.text,
        contains(lang == 'ar' ? 'كيديا' : 'Kidia'),
      );
      final other = parseStoreInformation(
        footer(tagline),
        Uri.https('merchant.example', '/'),
        lang,
      );
      expect(other.introduction.single.spans.single.text, tagline);
      final updated = parseStoreInformation(footer('Updated'), origin, lang);
      expect(updated.introduction.single.spans.single.text, 'Updated');
      final page = parseStoreInformation(
        '${footer(tagline)}<nav><a href="/us/">About Us</a></nav>',
        origin,
        lang,
      );
      expect(page.introduction, isEmpty);
      expect(page.links[StoreTopic.about]?.path, '/us/');
    }
  });
  test('web preview reads only the same store’s public directory', () {
    final origin = Uri.https('kidiastore.com', '/privacy-policy/');
    Map page(String text, String url) => {
      'title': {'rendered': text},
      'link': url,
    };
    final pages = [
      page('عناوين الفروع', '/locations/'),
      page('About Us', 'https://merchant.example/us/'),
      page('شروط الشراء واستخدام متجر كيديا', '/store-terms/'),
      page('Terms &amp; Conditions', '/affiliate-terms/'),
      page('Shipping Info', 'javascript:void(0)'),
      null,
    ];
    final result = parsePreviewPages(pages, origin, 'en');
    expect(
      result.links.keys,
      unorderedEquals([StoreTopic.branches, StoreTopic.terms]),
    );
    expect(result.introduction, hasLength(4));
    final other = parsePreviewPages(
      pages.take(1).toList(),
      Uri.https('other.example'),
      'en',
    );
    expect(other.introduction, isEmpty);
    final actual = parsePreviewPages(
      [...pages, page('About Us', '/story/')],
      origin,
      'en',
    );
    expect(actual.introduction, isEmpty);
    expect(actual.links[StoreTopic.about]?.path, '/story/');
  });

  final source = Uri.parse('https://merchant.example/site/privacy/');
  test('uses published store content and only customer terms for shipping', () {
    final info = parseStoreInformation(
      '''
      <footer>
        <div><span class="widget-title">من نحن</span><div class="textwidget"><p>متجر الأطفال</p><script>hidden()</script></div></div>
        <a href="/terms-and-conditions/">Affiliate terms and conditions</a>
        <a href="/store-terms/">شروط الشراء واستخدام متجر الأطفال</a>
        <a href="/عناوين-الفروع/">عناوين الفروع</a>
        <a href="https://other.test/about/">About Us</a>
      </footer>
    ''',
      source,
      'en',
    );
    expect(info.introduction.single.spans.single.text, 'متجر الأطفال');
    expect(info.links[StoreTopic.about], isNull);
    expect(info.links[StoreTopic.terms]!.path, '/store-terms/');
    expect(
      info.links[StoreTopic.branches]!.pathSegments.first,
      'عناوين-الفروع',
    );
    final content = parsePrivacyPage(
      '<main><p>account</p><p>تكلفة الشحن</p><p>Check delivery details</p></main>',
    );
    expect(shippingParagraphs(content).map((b) => b.spans.single.text), [
      'تكلفة الشحن',
      'Check delivery details',
    ]);
  });

  test('honors language, paths and merchant boundaries', () {
    const markup = '''<footer>
      <a href="../en/about/">About Us</a><a href="../ar/about/">من نحن</a>
      <a href="/shipping-info/">Shipping Info</a>
      <a href="https://other.test/terms">Terms &amp; Conditions</a>
      <a href="https://user@merchant.example/terms">Terms of use</a>
      <a href="/affiliate-terms/">Terms &amp; Conditions</a>
      <a href="javascript:void(0)">فروعنا</a>
      <a href="//malicious.example/stores">Our Branches</a>
      <a href="/?logout=1">Our Stores</a>
    </footer>''';
    for (final language in ['ar', 'en']) {
      final info = parseStoreInformation(markup, source, language);
      expect(info.links, {
        StoreTopic.about: source.resolve('../$language/about/'),
        StoreTopic.shipping: source.resolve('/shipping-info/'),
      });
    }
  });

  test('every branch survives parsing including map and telephone links', () {
    final blocks = parsePrivacyPage('''<main><section>
      <article><h2>North</h2><div><a href="https://www.google.com/maps?cid=123">Directions</a>
        <a href="tel:+201234567890">Call</a></div></article>
      <article><h2>South</h2><p><a href="tel:*123%23">bad number</a></p></article>
    </section></main>''');
    final spans = blocks.expand((b) => b.spans);
    expect(spans.map((s) => s.text), containsAll(['North', 'South']));
    expect(spans.map((s) => s.linkUri?.toString()).whereType<String>(), [
      'https://www.google.com/maps?cid=123',
      'tel:+201234567890',
    ]);
  });
}
