import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/account/data/localized_store_article.dart';
import 'package:mobishop_store_app/features/account/data/privacy_page_parser.dart';
import 'package:mobishop_store_app/features/account/data/store_information.dart';
import 'package:mobishop_store_app/features/account/domain/privacy_page_block.dart';

void main() {
  final privacy = Uri.https('kidiastore.com', '/privacy-policy/');
  final source = parsePrivacyPage('''<article>
    <h2>حول هذه السياسة</h2>
    <p><a href="/refund_returns/">سياسة الدفع والاسترجاع</a></p>
    <p>النص الجديد</p>
  </article>''');
  String textOf(List<PrivacyBlock> rows) =>
      rows.expand((block) => block.spans).map((span) => span.text).join(' ');

  test(
    'language can switch twice without losing headings, links or updates',
    () {
      final english = localizedStoreArticle(privacy, 'en', source);
      expect(textOf(english), contains('About this policy'));
      expect(english.first.type, PrivacyBlockType.heading2);
      expect(english[1].spans.single.text, 'Payment and Returns Policy');
      expect(english[1].spans.single.linkUri, Uri.parse('/refund_returns/'));
      expect(english.last.spans.single.text, 'النص الجديد');
      expect(
        textOf(localizedStoreArticle(privacy, 'ar', source)),
        textOf(source),
      );
      expect(textOf(source), contains('حول هذه السياسة'));
    },
  );

  test('another store or unknown document always keeps its own words', () {
    for (final uri in [
      Uri.https('kidiastore.com.example', '/privacy-policy/'),
      Uri.https('merchant.example', '/privacy-policy/'),
      Uri.https('kidiastore.com', '/new-terms/'),
      Uri.https('kidiastore.com', '/other/privacy-policy/'),
      Uri.http('kidiastore.com', '/privacy-policy/'),
    ]) {
      expect(localizedStoreArticle(uri, 'en', source), same(source));
    }
  });

  test('the published page in the chosen language takes priority', () {
    const nav = '''<nav>
      <a href="/privacy/">سياسة الخصوصية</a>
      <a href="/privacy-en/">Privacy Policy</a>
      <a href="/en/">About us</a>
      <a href="/about/">من نحن</a>
    </nav>''';
    final en = parseStoreInformation(nav, privacy, 'en');
    final ar = parseStoreInformation(nav, privacy, 'ar');
    expect(en.links[StoreTopic.privacy]?.path, '/privacy-en/');
    expect(ar.links[StoreTopic.privacy]?.path, '/privacy/');
    expect(ar.links[StoreTopic.about]?.path, '/about/');
    expect(en.links[StoreTopic.about]?.path, '/en/');
  });

  test(
    'a directory keeps numbers and map destinations across language changes',
    () {
      final uri = Uri.https('kidiastore.com', '/عناوين-الفروع/');
      final original = parsePrivacyPage('''<article>
      <p>48 شارع الفتح، ترام فلمنج، الإسكندرية.</p>
      <p><a href="tel:01234567890">01234567890</a></p>
      <p><a href="https://www.google.com/maps?cid=88">الوصول للفرع</a></p>
    </article>''');
      final en = localizedStoreArticle(uri, 'en', original, isDirectory: true);
      expect(textOf(en), contains('48 El Fath Street'));
      expect(en[1].spans.single.text, '01234567890');
      expect(en[1].spans.single.linkUri, Uri.parse('tel:01234567890'));
      expect(
        en.last.spans.single.linkUri,
        Uri.parse('https://www.google.com/maps?cid=88'),
      );
      expect(
        localizedStoreArticle(uri, 'ar', original, isDirectory: true),
        same(original),
      );
      expect(localizedStoreArticle(uri, 'en', original), same(original));
    },
  );
}
