import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:html/parser.dart' as html;

import '../../../core/app_design/store_privacy_provider.dart';
import '../../../core/commerce/commerce_connection.dart';
import '../../../core/config/app_config.dart';
import '../domain/privacy_page_block.dart';
import 'privacy_page_fetcher.dart';
import 'privacy_page_parser.dart';
import 'store_introductions.dart';

enum StoreTopic { about, branches, shipping, terms, privacy }

class StoreInformation {
  const StoreInformation({this.links = const {}, this.introduction = const []});
  final Map<StoreTopic, Uri> links;
  final List<PrivacyBlock> introduction;
}

// Read published navigation rather than guessing page slugs. A merchant may
// use localized permalinks, or have separate customer and affiliate terms.
StoreInformation parseStoreInformation(
  String markup,
  Uri source,
  String language,
) {
  final document = html.parse(markup);
  final links = <StoreTopic, Uri>{};
  final preferred = <StoreTopic>{};
  final arabic = RegExp(r'[\u0600-\u06ff]');
  String normalize(String text) =>
      text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  for (final anchor in document.querySelectorAll(
    'footer a[href], #footer a[href], nav a[href], .footer a[href]',
  )) {
    final label = normalize(anchor.text);
    final topic = switch (label) {
      'about us' || 'about' || 'من نحن' || 'عن المتجر' => StoreTopic.about,
      'store locator' ||
      'our stores' ||
      'our branches' ||
      'locations' ||
      'store locations' ||
      'فروعنا' ||
      'عناوين الفروع' ||
      'الفروع' => StoreTopic.branches,
      'shipping' ||
      'shipping info' ||
      'shipping information' ||
      'shipping policy' ||
      'delivery information' ||
      'الشحن' ||
      'معلومات الشحن' ||
      'سياسة الشحن' ||
      'الشحن والتوصيل' => StoreTopic.shipping,
      'terms of use' ||
      'terms and conditions' ||
      'terms & conditions' ||
      'terms of service' ||
      'الشروط والأحكام' ||
      'الشروط والاحكام' ||
      'شروط الاستخدام' ||
      'شروط الشراء' => StoreTopic.terms,
      'privacy policy' || 'سياسة الخصوصية' => StoreTopic.privacy,
      _ when label.startsWith('شروط الشراء واستخدام ') => StoreTopic.terms,
      _ => null,
    };
    if (topic == null || preferred.contains(topic)) continue;
    final href = anchor.attributes['href']!.trim();
    final parsed = Uri.tryParse(href);
    if (parsed == null || href.isEmpty || href.startsWith('#')) continue;
    final uri = safeStorePrivacyUri(source.resolveUri(parsed).toString());
    if (uri == null ||
        uri.origin != source.origin ||
        uri.hasQuery ||
        uri.hasFragment ||
        RegExp(
          r'affiliate|partner-terms',
          caseSensitive: false,
        ).hasMatch(uri.path)) {
      continue;
    }
    final matches = arabic.hasMatch(label) == (language == 'ar');
    if (matches) preferred.add(topic);
    if (matches || !links.containsKey(topic)) links[topic] = uri;
  }

  // Some storefronts publish the introduction directly in a footer widget.
  var intro = const <PrivacyBlock>[];
  if (!links.containsKey(StoreTopic.about)) {
    for (final heading in document.querySelectorAll(
      'footer .widget-title, #footer .widget-title, footer h3, footer h4',
    )) {
      if (!{
        'من نحن',
        'عن المتجر',
        'about us',
        'about',
      }.contains(normalize(heading.text))) {
        continue;
      }
      final text = heading.parent?.querySelector('.textwidget, p');
      if (text != null) {
        intro = parsePrivacyPage('<article>${text.outerHtml}</article>');
        if (intro.isNotEmpty) break;
      }
    }
  }
  return StoreInformation(
    links: links,
    introduction: localizedIntroduction(source, language, intro),
  );
}

StoreInformation parsePreviewPages(
  List<dynamic> pages,
  Uri source,
  String language,
) {
  final markup = StringBuffer('<nav>');
  for (final page in pages.whereType<Map>()) {
    final title = page['title'];
    final href = page['link'];
    if (title is! Map || title['rendered'] is! String || href is! String) {
      continue;
    }
    final text = html.parseFragment(title['rendered'] as String).text ?? '';
    markup.write(
      '<a href="${htmlEscape.convert(href)}">${htmlEscape.convert(text)}</a>',
    );
  }
  markup.write('</nav>');
  final result = parseStoreInformation(markup.toString(), source, language);
  if (result.links.containsKey(StoreTopic.about) ||
      !result.links.containsKey(StoreTopic.branches)) {
    return result;
  }
  return StoreInformation(
    links: result.links,
    introduction: directoryIntroduction(source, language),
  );
}

List<PrivacyBlock> shippingParagraphs(List<PrivacyBlock> terms) {
  final shipping = RegExp(
    r'الشحن|التوصيل|التسليم|\b(shipping|delivery|deliveries|postage)\b',
    caseSensitive: false,
  );
  final matches = terms
      .where(
        (block) =>
            (block.type == PrivacyBlockType.paragraph ||
                block.type == PrivacyBlockType.listItem) &&
            shipping.hasMatch(block.spans.map((span) => span.text).join()),
      )
      .toList();
  // Never infer charges or timelines from the absence of a shipping page.
  return matches.isEmpty ? terms : matches;
}

final storeInformationProvider = FutureProvider.autoDispose
    .family<StoreInformation, String>((ref, language) async {
      final policy = ref.watch(storePrivacyProvider);
      final store = AppConfig.isCmsPreview
          ? policy
          : safeStorePrivacyUri(AppConfig.apiBaseUrl);
      if (store == null) return const StoreInformation();
      final source = policy != null && policy.origin == store.origin
          ? policy
          : store;
      final fetcher = PrivacyPageFetcher();
      StoreInformation? directory;
      if (kIsWeb &&
          AppConfig.isCmsPreview &&
          AppConfig.commercePlatform == CommercePlatform.wooCommerce) {
        try {
          final pages = await fetcher.previewPages(source);
          final parsed = parsePreviewPages(pages, source, language);
          if (parsed.links.keys.any((key) => key != StoreTopic.privacy)) {
            directory = parsed;
          }
        } on Exception {
          // The editor may also run on a storefront without a public index.
        }
      }
      final result =
          directory ??
          await compute<(String, Uri, String), StoreInformation>(
            _parseNavigation,
            (
              await fetcher.fetchHtml(source, navigationLanguage: language),
              source,
              language,
            ),
          );
      // Reopening the menu should not pull the same public page on every tap.
      // Provider invalidation (e.g. a different policy) discards the cache.
      if (ref.mounted &&
          (result.links.isNotEmpty || result.introduction.isNotEmpty)) {
        final handle = ref.keepAlive();
        final expiry = Timer(const Duration(minutes: 3), handle.close);
        ref.onDispose(expiry.cancel);
      }
      return result;
    }, retry: (_, _) => null);

StoreInformation _parseNavigation((String, Uri, String) input) =>
    parseStoreInformation(input.$1, input.$2, input.$3);
