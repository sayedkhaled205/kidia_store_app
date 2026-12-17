import '../domain/privacy_page_block.dart';
import 'branch_translations.dart';
import 'store_article_translations.dart';

// A store with localized pages serves them directly. For a single-language
// document, match the exact published wording and retain all original links.
// Unrecognized text always remains visible, including revised conditions.
List<PrivacyBlock> localizedStoreArticle(
  Uri uri,
  String language,
  List<PrivacyBlock> source, {
  bool isDirectory = false,
}) {
  if (uri.scheme != 'https' ||
      uri.origin != 'https://kidiastore.com' ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return source;
  }
  final path = uri.pathSegments.where((part) => part.isNotEmpty).toList();
  if (path.length != 1) return source;
  final slug = path.first;
  final directory = isDirectory && slug == 'عناوين-الفروع';
  if (!directory &&
      !const {
        'privacy-policy',
        'store-terms',
        'refund_returns',
      }.contains(slug)) {
    return source;
  }
  if (language != 'en' && slug != 'privacy-policy') return source;
  final translations = directory
      ? branchTranslations
      : storeArticleTranslations;
  final whitespace = RegExp(r'\s+');
  PrivacyTextSpan localize(PrivacyTextSpan span) {
    final text = span.text.trim().replaceAll(whitespace, ' ');
    final maskedEmail = text == '[email protected]';
    if (maskedEmail && slug != 'privacy-policy') return span;
    if (language != 'en' && !maskedEmail) return span;
    final value = translations[text];
    if (value == null) return span;
    return PrivacyTextSpan(
      text: value,
      linkUri: maskedEmail ? null : span.linkUri,
    );
  }

  return [
    for (final block in source)
      PrivacyBlock(
        type: block.type,
        spans: block.spans.map(localize).toList(growable: false),
      ),
  ];
}
