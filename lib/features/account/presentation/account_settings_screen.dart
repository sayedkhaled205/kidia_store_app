import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_design/app_ui_controls.dart';
import '../../../core/app_design/store_privacy_provider.dart';
import '../../../core/commerce/commerce_connection.dart';
import '../../../core/config/app_config.dart';
import '../../auth/presentation/providers/auth_providers.dart';
import '../../page_builder/domain/cms_page_layout.dart';
import '../../page_builder/presentation/providers/cms_page_layout_providers.dart';
import '../../page_builder/presentation/widgets/cms_page_chrome.dart';
import '../data/store_information.dart';
import 'account_deletion_screen.dart';
import 'app_language_tile.dart';
import 'store_privacy_body_loader.dart';
import 'store_privacy_screen.dart';

class AccountSettingsScreen extends ConsumerWidget {
  const AccountSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ui = AppUiControlsScope.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final isArabic = language == 'ar';
    final auth = ref.watch(authControllerProvider).asData?.value;
    final session = auth?.isExpired == false ? auth : null;
    final pageLayout =
        ref.watch(cmsPageLayoutProvider('account')).value ??
        CmsPageLayout.fallback('account');
    final info = ref.watch(storeInformationProvider(language));
    final content = info.value ?? const StoreInformation();
    final links = content.links;
    final configuredPolicy = ref.watch(storePrivacyProvider);
    final localizedPolicy = links[StoreTopic.privacy];
    final policy =
        localizedPolicy != null &&
            (configuredPolicy == null ||
                localizedPolicy.origin == configuredPolicy.origin)
        ? localizedPolicy
        : configuredPolicy;
    final terms = links[StoreTopic.terms];
    final shipping = links[StoreTopic.shipping];
    final branches = links[StoreTopic.branches];
    final about = links[StoreTopic.about];
    final intro = content.introduction;
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    final canDelete =
        session != null &&
        !session.user.selfDeletionProtected &&
        !AppConfig.isCmsPreview &&
        AppConfig.commercePlatform == CommercePlatform.wooCommerce;
    final canSignOut =
        session != null && pageLayout.element('logout_button').enabled;

    Widget row(String key, String label, WidgetBuilder destination) => ListTile(
      key: Key(key),
      title: Text(label),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(
        context,
      ).push<void>(MaterialPageRoute(builder: destination)),
    );

    Widget article(StoreTopic topic, String title, Uri uri) {
      final loader = ref.read(storePrivacyBodyLoaderProvider);
      return row(
        'settings-${topic.name}',
        title,
        (_) => StorePrivacyScreen(
          uri: uri,
          documentTitle: title,
          branchLinks: topic == StoreTopic.branches,
          loadContent: switch (topic) {
            StoreTopic.about when about == null => () async => intro,
            StoreTopic.shipping when shipping == null =>
              () async => shippingParagraphs(await loader(uri)),
            _ => null,
          },
        ),
      );
    }

    const divider = Divider(
      height: 21,
      thickness: 0.7,
      indent: 18,
      endIndent: 18,
    );
    return Scaffold(
      backgroundColor: surface,
      appBar: AppBar(
        backgroundColor: surface,
        centerTitle: true,
        title: Text(isArabic ? 'الإعدادات' : 'Settings'),
      ),
      body: SafeArea(
        top: false,
        child: ListTileTheme(
          data: ListTileThemeData(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            minTileHeight: 59,
            iconColor: theme.colorScheme.onSurfaceVariant,
            titleTextStyle: theme.textTheme.titleMedium?.copyWith(
              fontSize: 17,
              fontWeight: FontWeight.w500,
            ),
          ),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 10),
            children: [
              const AppLanguageTile(),
              if (info.isLoading && !info.hasValue)
                // Reserve the information rows so account actions stay below
                // the pending links instead of moving under a customer's tap.
                const SizedBox(
                  height: 219,
                  child: Center(child: CircularProgressIndicator.adaptive()),
                )
              else if (info.hasError && !info.hasValue)
                ListTile(
                  key: const Key('settings-info-retry'),
                  title: Text(
                    isArabic
                        ? 'إعادة تحميل معلومات المتجر'
                        : 'Retry loading store information',
                  ),
                  trailing: const Icon(Icons.refresh),
                  onTap: () =>
                      ref.invalidate(storeInformationProvider(language)),
                ),
              if (about != null ||
                  intro.isNotEmpty ||
                  branches != null ||
                  shipping != null ||
                  terms != null) ...[
                divider,
                if (about != null || intro.isNotEmpty)
                  article(
                    StoreTopic.about,
                    isArabic ? 'من نحن' : 'About Us',
                    about ?? policy ?? Uri.parse(AppConfig.apiBaseUrl),
                  ),
                if (branches != null)
                  article(
                    StoreTopic.branches,
                    isArabic ? 'فروعنا' : 'Our Branches',
                    branches,
                  ),
                if (shipping != null || terms != null)
                  article(
                    StoreTopic.shipping,
                    isArabic ? 'معلومات الشحن' : 'Shipping Info',
                    shipping ?? terms!,
                  ),
              ],
              if (terms != null || policy != null) ...[
                divider,
                if (terms != null)
                  article(
                    StoreTopic.terms,
                    isArabic ? 'الشروط والأحكام' : 'Terms & Conditions',
                    terms,
                  ),
                if (policy != null)
                  row(
                    'store-privacy-policy',
                    isArabic ? 'سياسة الخصوصية' : 'Privacy Policy',
                    (_) => StorePrivacyScreen(uri: policy),
                  ),
              ],
              if (canDelete || canSignOut) divider,
              if (canDelete)
                row(
                  'account-delete',
                  isArabic ? 'حذف الحساب' : 'Delete account',
                  (_) => AccountDeletionScreen(userId: session.user.id),
                ),
              if (canSignOut)
                CmsElementFrame(
                  page: 'account',
                  component: pageLayout.element('logout_button'),
                  child: Center(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: Size(0, ui.number('logout_height')),
                        padding: EdgeInsets.symmetric(
                          horizontal: ui.number('logout_padding'),
                          vertical: 8,
                        ),
                        textStyle: theme.textTheme.labelLarge?.copyWith(
                          fontSize: ui.number('logout_font_size'),
                        ),
                        iconSize: ui.number('logout_icon_size'),
                      ),
                      key: const Key('account-sign-out'),
                      onPressed: () => _signOut(context, ref, isArabic),
                      icon: const Icon(Icons.logout_rounded),
                      label: Text(
                        ui.text(
                          'logout_label',
                          isArabic,
                          isArabic ? 'تسجيل الخروج' : 'Sign out',
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _signOut(
    BuildContext context,
    WidgetRef ref,
    bool isArabic,
  ) async {
    bool remoteFailed = false;
    try {
      await ref.read(authControllerProvider.notifier).signOut();
    } catch (_) {
      remoteFailed = true;
    }
    if (!context.mounted) {
      return;
    }
    final stillSignedIn = ref.read(authControllerProvider).value != null;
    final message = stillSignedIn
        ? (isArabic
              ? 'تعذر إكمال تسجيل الخروج. حاول مرة أخرى.'
              : 'Could not finish signing out. Please try again.')
        : remoteFailed
        ? (isArabic
              ? 'تم تسجيل الخروج من الجهاز. تعذر الاتصال بالخادم.'
              : 'Signed out on this device. The server could not be reached.')
        : (isArabic ? 'تم تسجيل الخروج.' : 'You have been signed out.');
    if (!stillSignedIn && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
