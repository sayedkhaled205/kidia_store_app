import 'package:mobishop_store_app/core/identity/customer_display_email.dart';
import 'package:flutter/material.dart';
import 'package:mobishop_store_app/core/app_design/app_ui_controls.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/core/theme/mobishop_colors.dart';
import 'package:mobishop_store_app/core/theme/mobishop_radius.dart';
import 'package:mobishop_store_app/core/theme/mobishop_spacing.dart';
import 'package:mobishop_store_app/features/auth/domain/entities/auth_session.dart';
import 'package:mobishop_store_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_footer_label.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/cms_page_chrome.dart';
import 'app_language_tile.dart';
import 'store_privacy_link.dart';
import 'account_deletion_screen.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  static const List<_AccountAction> _actions = <_AccountAction>[
    _AccountAction(
      id: 'orders',
      icon: Icons.receipt_long_outlined,
      arabicLabel: 'طلباتي',
      englishLabel: 'My orders',
    ),
    _AccountAction(
      id: 'addresses',
      icon: Icons.location_on_outlined,
      arabicLabel: 'العناوين المحفوظة',
      englishLabel: 'Saved addresses',
    ),
    _AccountAction(
      id: 'profile',
      icon: Icons.person_outline_rounded,
      arabicLabel: 'بيانات حسابي',
      englishLabel: 'My profile',
    ),
    _AccountAction(
      id: 'support',
      icon: Icons.support_agent_rounded,
      arabicLabel: 'خدمة العملاء',
      englishLabel: 'Customer service',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ui = AppUiControlsScope.of(context);
    final bool isArabic =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'ar';
    final AsyncValue<AuthSession?> authState = ref.watch(
      authControllerProvider,
    );
    final retainedSession = authState.asData?.value;
    final AuthSession? session = retainedSession?.isExpired == false
        ? retainedSession
        : null;
    final CmsPageLayout pageLayout =
        ref.watch(cmsPageLayoutProvider('account')).value ??
        CmsPageLayout.fallback('account');
    final CmsPageComponent summarySettings = pageLayout.element(
      'account_summary',
    );
    final CmsPageComponent menuSettings = pageLayout.element('account_menu');
    final List<_AccountAction> visibleActions = _visibleActions(menuSettings);
    final bool flat = menuSettings.boolean('compact_family', false);
    final bool isIos = Theme.of(context).platform == TargetPlatform.iOS;

    return CmsPageScaffold(
      layout: pageLayout,
      defaultTitle: isArabic ? 'حسابي' : 'Account',
      actions: <CmsPageHeaderAction>[
        CmsPageHeaderAction(
          type: 'cart',
          icon: Icons.shopping_bag_outlined,
          tooltip: isArabic ? 'السلة' : 'Cart',
          onPressed: () => context.push('/cart'),
        ),
      ],
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Use the space left by the actual header, tabs and system bars.
            // Keep natural text heights and allow scrolling only on overflow.
            final compact = isIos || constraints.maxHeight < 680;
            // Reserve the compact header, actions, language and footer first.
            // Share spare height between the four rows and the surrounding gaps.
            final rowInset = compact && !flat
                ? ((constraints.maxHeight - 520) / 12).clamp(0.0, 6.0)
                : 0.0;
            return ListView(
              primary: false,
              padding: EdgeInsetsDirectional.fromSTEB(
                cmsContentHorizontalPadding(pageLayout),
                compact ? 4 : MobiShopSpacing.md,
                cmsContentHorizontalPadding(pageLayout),
                compact ? 4 : MobiShopSpacing.xs,
              ),
              children: <Widget>[
                if (summarySettings.enabled)
                  CmsElementFrame(
                    component: summarySettings,
                    child: _AccountHeader(
                      compact: compact,
                      session: session,
                      loading: authState.isLoading,
                      isArabic: isArabic,
                      onSignIn: () => context.push('/auth'),
                      avatarSize: summarySettings.number('avatar_size', 66),
                      guestTitle: cmsFooterLabel(
                        summarySettings.string('guest_title', ''),
                        isArabic
                            ? 'تسجيل الدخول / إنشاء حساب'
                            : 'Sign in / Register',
                        const [
                          'Sign in / Register',
                          'Sign in / Create account',
                          'تسجيل الدخول / إنشاء حساب',
                        ],
                      ),
                      showEmail: summarySettings.boolean('show_email', true),
                      cardStyle: summarySettings.string(
                        'card_style',
                        'elevated',
                      ),
                    ),
                  ),
                if (authState.hasError) ...<Widget>[
                  const SizedBox(height: MobiShopSpacing.sm),
                  _SessionNotice(
                    message: isArabic
                        ? 'تعذر قراءة جلسة الحساب. يمكنك تسجيل الدخول من جديد.'
                        : 'Could not restore the account session. You can sign in again.',
                  ),
                ],
                if (menuSettings.enabled)
                  SizedBox(
                    height: compact ? 4 + 2 * rowInset : MobiShopSpacing.lg,
                  ),
                if (menuSettings.enabled)
                  CmsElementFrame(
                    component: menuSettings,
                    child: Card(
                      elevation: flat ? 0 : null,
                      margin: flat
                          ? const EdgeInsets.symmetric(horizontal: 16)
                          : null,
                      shape: flat ? const RoundedRectangleBorder() : null,
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: <Widget>[
                          for (
                            int index = 0;
                            index < visibleActions.length;
                            index++
                          ) ...<Widget>[
                            _AccountActionTile(
                              action: visibleActions[index],
                              rowInset: rowInset,
                              compact: compact,
                              flat: flat,
                              isArabic: isArabic,
                              onTap: () => _openAction(
                                context,
                                ref: ref,
                                session: session,
                                action: visibleActions[index],
                              ),
                            ),
                            if (!flat && index < visibleActions.length - 1)
                              Divider(height: compact ? 8 : null),
                          ],
                          if (!flat && visibleActions.isNotEmpty)
                            Divider(height: compact ? 8 : null),
                          if (compact)
                            Theme(
                              data: Theme.of(context).copyWith(
                                visualDensity: const VisualDensity(
                                  vertical: -2,
                                ),
                              ),
                              child: const AppLanguageTile(),
                            )
                          else
                            const AppLanguageTile(),
                        ],
                      ),
                    ),
                  ),
                Row(
                  children: [
                    const Expanded(child: StorePrivacyLink()),
                    if (session != null &&
                        !AppConfig.isCmsPreview &&
                        AppConfig.commercePlatform ==
                            CommercePlatform.wooCommerce)
                      Expanded(
                        child: TextButton.icon(
                          key: const Key('account-delete'),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => AccountDeletionScreen(
                                userId: session.user.id,
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.person_remove_outlined),
                          label: Text(
                            isArabic ? 'حذف الحساب' : 'Delete account',
                          ),
                        ),
                      ),
                  ],
                ),
                if (session != null &&
                    pageLayout.element('logout_button').enabled) ...<Widget>[
                  SizedBox(height: compact ? rowInset : MobiShopSpacing.xs),
                  CmsElementFrame(
                    component: pageLayout.element('logout_button'),
                    child: Center(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: Size(0, ui.number('logout_height')),
                          padding: EdgeInsets.symmetric(
                            horizontal: ui.number('logout_padding'),
                            vertical: 8,
                          ),
                          textStyle: TextStyle(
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
              ],
            );
          },
        ),
      ),
    );
  }

  List<_AccountAction> _visibleActions(CmsPageComponent settings) {
    return _actions
        .where((_AccountAction action) {
          return settings.boolean('show_${action.id}', true);
        })
        .toList(growable: false);
  }

  Future<void> _openAction(
    BuildContext context, {
    required WidgetRef ref,
    required AuthSession? session,
    required _AccountAction action,
  }) async {
    if ((session == null || session.isExpired) && action.id != 'support') {
      final signedIn = await context.push<bool>('/auth');
      if (!context.mounted || signedIn != true) return;
      final current = ref.read(authControllerProvider).value;
      if (current == null || current.isExpired) return;
    }
    if (!context.mounted) {
      return;
    }
    final String? route = switch (action.id) {
      'orders' => '/orders',
      'addresses' => '/addresses',
      'profile' => '/profile',
      'support' => '/support',
      _ => null,
    };
    if (route != null) {
      await context.push<void>(route);
    }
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
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _AccountHeader extends StatelessWidget {
  const _AccountHeader({
    required this.compact,
    required this.session,
    required this.loading,
    required this.isArabic,
    required this.onSignIn,
    required this.avatarSize,
    required this.guestTitle,
    required this.showEmail,
    required this.cardStyle,
  });

  final bool compact;
  final AuthSession? session;
  final bool loading;
  final bool isArabic;
  final VoidCallback onSignIn;
  final double avatarSize;
  final String guestTitle;
  final bool showEmail;
  final String cardStyle;

  @override
  Widget build(BuildContext context) {
    final AuthSession? current = session;
    final bool outlined = cardStyle == 'outlined';
    final bool elevated = cardStyle == 'elevated';
    return Card(
      elevation: elevated ? null : 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MobiShopRadius.md),
        side: outlined
            ? BorderSide(color: Theme.of(context).colorScheme.outlineVariant)
            : BorderSide.none,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: MobiShopSpacing.md,
          vertical: compact ? 4 : MobiShopSpacing.md,
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: avatarSize,
              height: avatarSize,
              decoration: const BoxDecoration(
                color: MobiShopColors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: Icon(
                current == null
                    ? Icons.person_outline_rounded
                    : Icons.person_rounded,
                size: avatarSize * 0.58,
                color: MobiShopColors.primaryDark,
              ),
            ),
            const SizedBox(width: MobiShopSpacing.md),
            Expanded(
              child: loading
                  ? const LinearProgressIndicator(
                      key: Key('account-session-loading'),
                      minHeight: 3,
                    )
                  : current == null
                  ? InkWell(
                      key: const Key('account-sign-in'),
                      borderRadius: BorderRadius.circular(MobiShopRadius.md),
                      onTap: onSignIn,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    guestTitle,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(fontWeight: FontWeight.w900),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    isArabic
                                        ? 'تابع طلباتك وبياناتك'
                                        : 'Manage your orders and details',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: MobiShopColors.textSecondary,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          current.user.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                        if (showEmail &&
                            customerDisplayEmail(
                              current.user.email,
                            ).isNotEmpty) ...<Widget>[
                          const SizedBox(height: 4),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              customerDisplayEmail(current.user.email),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: MobiShopColors.textSecondary,
                                  ),
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountActionTile extends StatelessWidget {
  const _AccountActionTile({
    required this.action,
    required this.rowInset,
    required this.compact,
    this.flat = false,
    required this.isArabic,
    required this.onTap,
  });

  final _AccountAction action;
  final double rowInset;
  final bool compact;
  final bool flat;
  final bool isArabic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final compactCards = !flat && compact;
    return ListTile(
      key: Key('account-action-${action.id}'),
      visualDensity: compactCards ? const VisualDensity(vertical: -1) : null,
      contentPadding: EdgeInsets.symmetric(
        horizontal: MobiShopSpacing.md,
        vertical: compactCards ? rowInset : MobiShopSpacing.xs,
      ),
      minTileHeight: flat ? (compact ? 48 : 64) : null,
      leading: flat
          ? Icon(action.icon, size: 24, color: MobiShopColors.textPrimary)
          : Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: MobiShopColors.primaryLight,
                borderRadius: BorderRadius.circular(MobiShopRadius.sm),
              ),
              child: Icon(action.icon, color: MobiShopColors.primaryDark),
            ),
      title: Text(
        action.label(isArabic),
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: flat ? FontWeight.w400 : FontWeight.w800,
          fontSize: flat ? 16 : null,
        ),
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}

class _SessionNotice extends StatelessWidget {
  const _SessionNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(MobiShopSpacing.sm),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(MobiShopRadius.md),
      ),
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
      ),
    );
  }
}

class _AccountAction {
  const _AccountAction({
    required this.id,
    required this.icon,
    required this.arabicLabel,
    required this.englishLabel,
  });

  final String id;
  final IconData icon;
  final String arabicLabel;
  final String englishLabel;

  String label(bool isArabic) => isArabic ? arabicLabel : englishLabel;
}
