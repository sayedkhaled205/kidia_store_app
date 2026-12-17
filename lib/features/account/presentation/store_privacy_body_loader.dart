import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_locale_provider.dart';
import '../data/privacy_page_fetcher.dart';
import '../data/privacy_page_parser.dart';
import '../domain/privacy_page_block.dart';

typedef StorePrivacyBodyLoader = Future<List<PrivacyBlock>> Function(Uri uri);

Future<List<PrivacyBlock>> _loadWithDio(Uri uri, String language) async {
  final html = await PrivacyPageFetcher().fetchHtml(
    uri,
    articleLanguage: language,
  );
  return parsePrivacyPage(html);
}

/// Injectable loader for the merchant's published privacy page body.
/// Replaces the old external-browser launcher: the app now fetches and
/// renders the real page content inside a native screen.
final storePrivacyBodyLoaderProvider = Provider<StorePrivacyBodyLoader>((ref) {
  final language = ref.watch(appLocaleProvider).languageCode;
  return (uri) => _loadWithDio(uri, language);
});
