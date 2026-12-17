import 'package:flutter/gestures.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_preferences_screen.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';

import '../data/localized_store_article.dart';
import '../domain/privacy_page_block.dart';
import 'branch_cards.dart';
import 'store_privacy_body_loader.dart';

class PrivacyChoicesButton extends StatelessWidget {
  const PrivacyChoicesButton({super.key});

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    return TextButton.icon(
      key: const Key('privacy-choices'),
      onPressed: () => Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const TelemetryPreferencesScreen()),
      ),
      icon: const Icon(Icons.tune),
      label: Text(ar ? 'اختيارات الخصوصية' : 'Privacy choices'),
    );
  }
}

/// Full scrollable screen showing the merchant's real published privacy
/// page content (not a browser/webview and not site navigation chrome).
class StorePrivacyScreen extends ConsumerStatefulWidget {
  const StorePrivacyScreen({
    required this.uri,
    this.documentTitle,
    this.loadContent,
    this.branchLinks = false,
    super.key,
  });
  final Uri uri;
  final String? documentTitle;
  final Future<List<PrivacyBlock>> Function()? loadContent;
  final bool branchLinks;

  @override
  ConsumerState<StorePrivacyScreen> createState() => _StorePrivacyScreenState();
}

class _StorePrivacyScreenState extends ConsumerState<StorePrivacyScreen> {
  late Future<List<PrivacyBlock>> _future;
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void initState() {
    super.initState();
    _future =
        widget.loadContent?.call() ??
        ref.read(storePrivacyBodyLoaderProvider)(widget.uri);
  }

  void _retry() {
    setState(() {
      _future =
          widget.loadContent?.call() ??
          ref.read(storePrivacyBodyLoaderProvider)(widget.uri);
    });
  }

  @override
  void dispose() {
    _clearRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          widget.documentTitle ?? (ar ? 'سياسة الخصوصية' : 'Privacy Policy'),
        ),
      ),
      // App preferences stay reachable even while the policy is offline.
      bottomNavigationBar:
          widget.documentTitle == null && !AppConfig.isCmsPreview
          ? const SafeArea(top: false, child: PrivacyChoicesButton())
          : null,
      body: FutureBuilder<List<PrivacyBlock>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final original = snapshot.data;
          if (snapshot.hasError || original == null || original.isEmpty) {
            return _buildError(ar);
          }
          final blocks = localizedStoreArticle(
            widget.uri,
            Localizations.localeOf(context).languageCode,
            original,
            isDirectory: widget.branchLinks,
          );
          _clearRecognizers();
          if (widget.branchLinks) {
            final cards = buildBranchCards(context, blocks, _openContact);
            if (cards != null) return cards;
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final block in blocks) _buildBlock(block)],
            ),
          );
        },
      ),
    );
  }

  Widget _buildError(bool ar) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.documentTitle == null
                  ? (ar
                        ? 'تعذر تحميل سياسة الخصوصية. حاول مرة أخرى.'
                        : 'Unable to load the privacy policy. Please retry.')
                  : (ar
                        ? 'تعذر تحميل الصفحة. حاول مرة أخرى.'
                        : 'Unable to load the page. Please retry.'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              key: const Key('store-privacy-retry'),
              onPressed: _retry,
              child: Text(ar ? 'إعادة المحاولة' : 'Retry'),
            ),
          ],
        ),
      ),
    );
  }

  void _clearRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  Widget _buildBlock(PrivacyBlock block) {
    final start = RegExp(
      r'[A-Za-z\u0590-\u08ff]',
    ).firstMatch(block.spans.map((span) => span.text).join())?.group(0);
    final direction = start == null
        ? Directionality.of(context)
        : start.codeUnitAt(0) >= 0x0590
        ? TextDirection.rtl
        : TextDirection.ltr;
    final theme = Theme.of(context).textTheme;
    final style = switch (block.type) {
      PrivacyBlockType.heading1 => theme.headlineSmall,
      PrivacyBlockType.heading2 => theme.titleLarge,
      PrivacyBlockType.heading3 => theme.titleMedium,
      PrivacyBlockType.paragraph => theme.bodyMedium,
      PrivacyBlockType.listItem => theme.bodyMedium,
    };
    final text = SelectableText.rich(
      TextSpan(children: [for (final span in block.spans) _span(span, style)]),
    );
    final padded = Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: block.type == PrivacyBlockType.listItem
          ? Padding(
              padding: const EdgeInsetsDirectional.only(start: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  '),
                  Expanded(child: text),
                ],
              ),
            )
          : text,
    );
    return SizedBox(
      width: double.infinity,
      child: Directionality(textDirection: direction, child: padded),
    );
  }

  Future<void> _openContact(Uri link) async {
    if (!widget.branchLinks || !isBranchContactLink(link)) return;

    try {
      if (await launchUrl(link, mode: LaunchMode.externalApplication)) {
        return;
      }
    } on Exception {
      // Calls and maps may be unavailable on tablets and emulators.
    }
    if (!mounted) return;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          arabic
              ? 'تعذر فتح الرابط على هذا الجهاز.'
              : 'This device could not open the link.',
        ),
      ),
    );
  }

  InlineSpan _span(PrivacyTextSpan span, TextStyle? style) {
    // Only a branch directory can hand a map or phone link to the OS.
    final target = span.linkUri;
    final link = target == null ? null : widget.uri.resolveUri(target);
    if (widget.branchLinks && link != null && isBranchContactLink(link)) {
      return _actionSpan(span, style, () => _openContact(link));
    }
    // The primary privacy page can open other store policies natively.
    if (widget.documentTitle != null ||
        link == null ||
        link.scheme != 'https' ||
        link.userInfo.isNotEmpty ||
        link.origin != widget.uri.origin ||
        link.hasQuery ||
        link.hasFragment ||
        !const {
          'refund_returns',
          'refund-policy',
          'returns',
          'return-policy',
          'store-terms',
          'terms-of-service',
          'terms-and-conditions',
        }.contains(
          link.pathSegments.lastWhere((s) => s.isNotEmpty, orElse: () => ''),
        )) {
      return TextSpan(text: span.text, style: style);
    }
    return _actionSpan(
      span,
      style,
      () => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) =>
              StorePrivacyScreen(uri: link, documentTitle: span.text.trim()),
        ),
      ),
    );
  }

  InlineSpan _actionSpan(
    PrivacyTextSpan span,
    TextStyle? style,
    VoidCallback onTap,
  ) {
    final recognizer = TapGestureRecognizer()..onTap = onTap;
    _recognizers.add(recognizer);
    return TextSpan(
      text: span.text,
      style: style?.copyWith(
        color: Theme.of(context).colorScheme.primary,
        decoration: TextDecoration.underline,
      ),
      recognizer: recognizer,
    );
  }
}

bool isBranchContactLink(Uri link) {
  if (link.scheme == 'tel') {
    return RegExp(r'^tel:\+?[0-9]{5,15}$').hasMatch(link.toString());
  }
  if (link.scheme != 'https' ||
      link.userInfo.isNotEmpty ||
      link.hasPort ||
      link.hasFragment ||
      link.toString().length > 2048) {
    return false;
  }
  if (link.host == 'maps.app.goo.gl') {
    return !link.hasQuery && RegExp(r'^/[a-zA-Z0-9]+$').hasMatch(link.path);
  }
  if (link.host != 'www.google.com') return false;
  final query = link.queryParameters;
  return switch (link.path) {
    '/maps' =>
      query.length == 1 && RegExp(r'^[0-9]+$').hasMatch(query['cid'] ?? ''),
    '/maps/search/' =>
      query.length == 2 &&
          query['api'] == '1' &&
          (query['query'] ?? '').trim().isNotEmpty,
    _ => false,
  };
}
