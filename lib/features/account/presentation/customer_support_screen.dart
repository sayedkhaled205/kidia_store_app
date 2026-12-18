import 'package:flutter/material.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/preview_edit_region.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/core/app_design/app_support_provider.dart';
import 'package:mobishop_store_app/core/app_design/store_privacy_provider.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/core/theme/mobishop_colors.dart';
import 'package:mobishop_store_app/core/theme/mobishop_radius.dart';
import 'package:mobishop_store_app/core/theme/mobishop_spacing.dart';
import 'package:mobishop_store_app/features/account/presentation/customer_phone_format.dart';
import 'package:mobishop_store_app/features/account/presentation/store_privacy_screen.dart';
import 'package:mobishop_store_app/features/cart/presentation/widgets/cart_icon_button.dart';
import 'package:url_launcher/url_launcher.dart';

class CustomerSupportScreen extends StatelessWidget {
  const CustomerSupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bool isArabic = _isArabic(context);
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(isArabic ? 'خدمة العملاء' : 'Customer service'),
        actions: <Widget>[
          CartIconButton(onPressed: () => context.push('/cart')),
        ],
      ),
      body: _SupportContent(isArabic: isArabic),
    );
  }
}

class _SupportContent extends ConsumerWidget {
  const _SupportContent({required this.isArabic});

  final bool isArabic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final support = ref.watch(appSupportProvider);
    final List<_SupportAction> actions = <_SupportAction>[
      if (support.whatsapp.isNotEmpty)
        _SupportAction(
          id: 'whatsapp',
          icon: Icons.chat_outlined,
          label: isArabic ? 'واتساب' : 'WhatsApp',
          value: localEgyptianPhoneNumber(support.whatsapp),
          uri: _whatsappUri(support.whatsapp),
        ),
      if (support.email.isNotEmpty)
        _SupportAction(
          id: 'email',
          icon: Icons.email_outlined,
          label: isArabic ? 'البريد الإلكتروني' : 'Email',
          value: support.email,
          uri: Uri(
            scheme: 'mailto',
            path: support.email,
            queryParameters: <String, String>{
              'subject': isArabic
                  ? 'خدمة عملاء MobiShop'
                  : 'MobiShop customer service',
            },
          ),
        ),
    ];
    return ListView(
      padding: const EdgeInsets.all(MobiShopSpacing.md),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(MobiShopSpacing.lg),
          decoration: BoxDecoration(
            color: MobiShopColors.primaryLight,
            borderRadius: BorderRadius.circular(MobiShopRadius.lg),
          ),
          child: Column(
            children: <Widget>[
              const Icon(
                Icons.support_agent_rounded,
                size: 64,
                color: MobiShopColors.primaryDark,
              ),
              const SizedBox(height: MobiShopSpacing.sm),
              Text(
                isArabic ? 'إحنا هنا علشان نساعدك' : 'We are here to help',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: MobiShopSpacing.xs),
              Text(
                isArabic
                    ? 'اختار طريقة التواصل المناسبة، وسيتم فتحها في التطبيق المخصص.'
                    : 'Choose a contact method and it will open in its dedicated app.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: MobiShopColors.textSecondary,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: MobiShopSpacing.lg),
        for (int index = 0; index < actions.length; index++) ...<Widget>[
          PreviewEditRegion(
            page: 'account',
            target: 'controls:support',
            item: actions[index].id == 'email'
                ? 'support_contact_email'
                : 'support_whatsapp',
            child: Card(
              key: Key('support-action-${actions[index].id}'),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: MobiShopSpacing.md,
                  vertical: MobiShopSpacing.sm,
                ),
                leading: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: MobiShopColors.primaryLight,
                    borderRadius: BorderRadius.circular(MobiShopRadius.sm),
                  ),
                  child: Icon(
                    actions[index].icon,
                    color: MobiShopColors.primaryDark,
                  ),
                ),
                title: Text(
                  actions[index].label,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    actions[index].value,
                    textAlign: isArabic ? TextAlign.right : TextAlign.left,
                  ),
                ),
                trailing: const Icon(Icons.open_in_new_rounded),
                onTap: () => _open(context, actions[index].uri),
              ),
            ),
          ),
          if (index < actions.length - 1)
            const SizedBox(height: MobiShopSpacing.sm),
        ],
        // Both guests and members can reach support without a policy URL.
        if (!AppConfig.isCmsPreview && ref.watch(storePrivacyProvider) == null)
          const PrivacyChoicesButton(),
      ],
    );
  }

  Future<void> _open(BuildContext context, Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Display the same feedback if the device has no app for this contact.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              isArabic
                  ? 'تعذر فتح وسيلة التواصل.'
                  : 'Could not open this contact method.',
            ),
          ),
        );
    }
  }

  Uri _whatsappUri(String phone) {
    final String digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    return Uri(
      scheme: 'whatsapp',
      host: 'send',
      queryParameters: {'phone': digits},
    );
  }
}

class _SupportAction {
  const _SupportAction({
    required this.id,
    required this.icon,
    required this.label,
    required this.value,
    required this.uri,
  });

  final String id;
  final IconData icon;
  final String label;
  final String value;
  final Uri uri;
}

bool _isArabic(BuildContext context) =>
    Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';
