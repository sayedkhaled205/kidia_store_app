import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mobishop_store_app/features/account/data/store_information.dart';
import 'package:mobishop_store_app/features/account/data/storage/account_deletion_receipt_store.dart';
import 'package:mobishop_store_app/features/auth/application/auth_controller.dart';
import 'package:mobishop_store_app/features/account/presentation/account_deletion_screen.dart';
import 'package:mobishop_store_app/features/account/presentation/store_privacy_body_loader.dart';
import '../../../support/viewport_rotation.dart';
import 'package:mobishop_store_app/core/app_design/store_privacy_provider.dart';
import 'package:mobishop_store_app/core/app_design/app_ui_controls.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/features/account/presentation/account_screen.dart';
import 'package:mobishop_store_app/features/account/presentation/customer_support_screen.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_runtime.dart';
import 'package:mobishop_store_app/core/theme/mobishop_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/preview_identity_provider.dart';
import 'package:mobishop_store_app/features/auth/domain/entities/auth_identity.dart';
import 'package:mobishop_store_app/features/auth/domain/entities/auth_session.dart';
import 'package:mobishop_store_app/features/auth/domain/entities/auth_user.dart';
import 'package:mobishop_store_app/features/auth/domain/entities/social_auth.dart';
import 'package:mobishop_store_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:mobishop_store_app/features/auth/presentation/auth_screen.dart';
import 'package:mobishop_store_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:mobishop_store_app/features/auth/presentation/providers/native_auth_providers.dart';

import '../../auth/support/idle_native_auth_actions.dart';

void main() {
  for (final language in ['ar', 'en']) {
    for (final signedIn in [false, true]) {
      for (final flat in [false, true]) {
        testWidgets(
          '360x780 account fits above tabs: $language signedIn=$signedIn flat=$flat',
          (tester) async {
            await _openAccount(
              tester,
              language: language,
              signedIn: signedIn,
              flat: flat,
            );
            final position = tester
                .state<ScrollableState>(find.byType(Scrollable).first)
                .position;
            expect(position.maxScrollExtent, 0);
            if (!flat) {
              final orders = tester.getCenter(
                find.byKey(const Key('account-action-orders')),
              );
              final addresses = tester.getCenter(
                find.byKey(const Key('account-action-addresses')),
              );
              expect(addresses.dy - orders.dy, inInclusiveRange(83, 89));
            }
            expect(position.physics.shouldAcceptUserOffset(position), isFalse);
            final tabs = tester.getTopLeft(find.byKey(const Key('tabs')));
            for (final key in [
              'account-action-orders',
              'account-action-addresses',
              'account-action-profile',
              'account-action-support',
              'account-settings',
              if (!signedIn) 'account-sign-in',
            ]) {
              final item = find.byKey(Key(key));
              expect(item.hitTestable(), findsOneWidget, reason: key);
              expect(tester.getBottomLeft(item).dy, lessThanOrEqualTo(tabs.dy));
            }
            for (final hidden in [
              'account-language',
              'store-privacy-policy',
              'account-delete',
              'account-sign-out',
            ]) {
              expect(find.byKey(Key(hidden)), findsNothing);
            }
            final gear = find.byKey(const Key('account-settings'));
            final globe = find.byKey(const Key('account-language-shortcut'));
            final cart = find.byKey(const Key('account-cart'));
            expect(
              tester.getCenter(gear).dx,
              lessThan(tester.getCenter(globe).dx),
            );
            for (final shortcut in [gear, globe]) {
              final icon = find.descendant(
                of: shortcut,
                matching: find.byType(Icon),
              );
              final render = tester.renderObject<RenderBox>(icon);
              expect(
                render.getTransformTo(null).getMaxScaleOnAxis(),
                closeTo(1.32, 0.001),
              );
              expect(
                tester.getCenter(icon).dx,
                closeTo(tester.getCenter(shortcut).dx, 0.1),
              );
            }
            expect(tester.getCenter(globe).dx, lessThan(180));
            expect(tester.getCenter(cart).dx, greaterThan(260));
            expect(
              find.text(language == 'ar' ? 'حسابي' : 'Account'),
              findsNothing,
            );
            await tester.tap(globe);
            await tester.pumpAndSettle();
            expect(find.byKey(const Key('app-language-en')), findsOneWidget);
            await tester.tap(find.byKey(const Key('app-language-ar')));
            await tester.pumpAndSettle();
            await tester.tap(cart);
            await tester.pumpAndSettle();
            expect(find.text('TEST CART'), findsOneWidget);
            await tester.tap(find.byType(BackButton));
            await tester.pumpAndSettle();
            await _openSettings(tester);
            expect(
              find.text(language == 'ar' ? 'الإعدادات' : 'Settings'),
              findsOneWidget,
            );
            for (final key in [
              'account-language',
              'settings-about',
              'settings-branches',
              'settings-shipping',
              'settings-terms',
              'store-privacy-policy',
            ]) {
              expect(
                find.byKey(Key(key)).hitTestable(),
                findsOneWidget,
                reason: key,
              );
            }
            for (final key in ['account-delete', 'account-sign-out']) {
              expect(
                find.byKey(Key(key)),
                signedIn ? findsOneWidget : findsNothing,
              );
            }
            await tester.tap(find.byKey(const Key('account-language')));
            await tester.pumpAndSettle();
            expect(find.byKey(const Key('app-language-ar')), findsOneWidget);
            await tester.tap(find.byKey(const Key('app-language-en')));
            await tester.pumpAndSettle();
            final policy = find.byKey(const Key('store-privacy-policy'));
            expect(
              find.byKey(const Key('account-privacy-choices')),
              findsNothing,
            );
            expect(find.byKey(const Key('privacy-choices')), findsNothing);
            expect(find.text('Privacy choices'), findsNothing);
            expect(find.text('اختيارات الخصوصية'), findsNothing);
            if (!flat) {
              await tester.tap(policy);
              await tester.pumpAndSettle();
              expect(
                find.byKey(const Key('store-privacy-retry')),
                findsOneWidget,
              );
              await _openPrivacyChoices(tester);
            }
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  for (final signedIn in [false, true]) {
    testWidgets(
      'without a privacy URL, support offers choices: signedIn=$signedIn',
      (tester) async {
        await _openAccount(tester, signedIn: signedIn, policy: false);
        expect(find.byKey(const Key('store-privacy-policy')), findsNothing);
        expect(find.byKey(const Key('privacy-choices')), findsNothing);
        await tester.tap(find.byKey(const Key('account-action-support')));
        await tester.pumpAndSettle();
        await _openPrivacyChoices(tester);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final scale in [1.0, 1.6]) {
    testWidgets(
      'short or enlarged account can scroll to sign out: scale=$scale',
      (tester) async {
        await _openAccount(
          tester,
          signedIn: true,
          height: scale == 1 ? 480 : 780,
          scale: scale,
        );
        await _openSettings(tester);
        await tester.scrollUntilVisible(
          find.byKey(const Key('account-sign-out')),
          100,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('account-sign-out')).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final language in ['ar', 'en']) {
    testWidgets(
      'only a verified protected profile hides deletion in $language',
      (tester) async {
        final auth = _TransitionAuth();
        await _openAccount(
          tester,
          signedIn: true,
          language: language,
          height: 1100,
          auth: auth,
        );
        final protected = AuthSession.fromJson({
          'token': 'fixture-protected',
          'expires_at': '2099-01-01T00:00:00Z',
          'user': {'id': 19, 'email': '', 'self_deletion_protected': true},
        });
        auth.restore(AuthSession.fromJson(protected.toJson()));
        await tester.pumpAndSettle();
        await _openSettings(tester);
        expect(find.byKey(const Key('account-delete')), findsNothing);
        expect(find.byKey(const Key('account-sign-out')), findsOneWidget);
        expect(find.byKey(const Key('store-privacy-policy')), findsOneWidget);

        // A normal phone-only customer on the same device has no email either.
        for (final flag in [null, false, 'true', 1]) {
          auth.restore(
            AuthSession.fromJson({
              'token': 'fixture-customer',
              'expires_at': '2099-01-01T00:00:00Z',
              'user': {'id': 7, 'email': '', 'self_deletion_protected': ?flag},
            }),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('account-delete')), findsOneWidget);
          expect(find.byKey(const Key('account-sign-out')), findsOneWidget);
        }
      },
    );
  }

  for (final unavailable in [false, true]) {
    testWidgets(
      'deletion remains discoverable when availability fails=$unavailable',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 1200);
        addTearDown(tester.view.reset);
        FlutterSecureStorage.setMockInitialValues({});
        var checks = 0;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(_SignedInRepository()),
              nativeAuthActionsProvider.overrideWithValue(
                IdleNativeAuthActions(),
              ),
              accountDeletionAvailabilityProvider.overrideWith((ref) async {
                checks++;
                if (unavailable) {
                  throw StateError('Temporary connection failure');
                }
                return false;
              }),
              cmsPageLayoutProvider(
                'account',
              ).overrideWith((_) async => CmsPageLayout.fallback('account')),
            ],
            child: const MaterialApp(home: Scaffold(body: AccountScreen())),
          ),
        );
        await tester.pumpAndSettle();
        await _openSettings(tester);
        expect(find.byKey(const Key('account-delete')), findsOneWidget);
        expect(
          checks,
          0,
          reason: 'Check on the deletion screen, where errors can be retried',
        );
        await tester.tap(find.byKey(const Key('account-delete')));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<AccountDeletionScreen>(find.byType(AccountDeletionScreen))
              .userId,
          7,
        );
        expect(checks, greaterThanOrEqualTo(1));
        expect(find.byKey(const Key('request-account-deletion')), findsNothing);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('account-delete')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final action in ['orders', 'addresses', 'profile']) {
    for (final outcome in ['success', 'cancel', 'false-success']) {
      testWidgets('$action continues only after real sign-in: $outcome', (
        tester,
      ) async {
        final auth = _TransitionAuth();
        final router = GoRouter(
          initialLocation: '/account',
          routes: [
            GoRoute(path: '/account', builder: (_, _) => const AccountScreen()),
            GoRoute(
              path: '/$action',
              builder: (_, _) => const Scaffold(body: Text('DESTINATION')),
            ),
            GoRoute(
              path: '/auth',
              builder: (context, _) => Scaffold(
                body: TextButton(
                  child: const Text('finish fixture'),
                  onPressed: () {
                    if (outcome == 'success') auth.publish();
                    context.pop(outcome != 'cancel');
                  },
                ),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(() => auth),
              cmsPageLayoutProvider(
                'account',
              ).overrideWith((_) async => CmsPageLayout.fallback('account')),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(Key('account-action-$action')));
        await tester.tap(find.byKey(Key('account-action-$action')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('finish fixture'));
        await tester.pumpAndSettle();
        expect(
          find.text('DESTINATION'),
          outcome == 'success' ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
  for (final screenSize in [const Size(375, 812), const Size(390, 844)]) {
    for (final language in ['en', 'ar']) {
      for (final hasReceipt in [false, true]) {
        testWidgets(
          'iPhone $screenSize $language receipt=$hasReceipt published account cards fit above navigation',
          (tester) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = screenSize;
            tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
            tester.view.viewPadding = const FakeViewPadding(
              top: 44,
              bottom: 34,
            );
            addTearDown(tester.view.reset);
            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  authRepositoryProvider.overrideWithValue(
                    _SignedInRepository(),
                  ),
                  accountDeletionAvailabilityProvider.overrideWith(
                    (ref) async => true,
                  ),
                  accountDeletionReceiptProvider.overrideWith(
                    (ref) async => hasReceipt
                        ? const AccountDeletionReceipt(
                            receipt: 'fixture',
                            userId: 7,
                            sessionHash: 'fixture',
                          )
                        : null,
                  ),
                  storePrivacyProvider.overrideWithValue(
                    Uri.parse('https://merchant.example/privacy'),
                  ),
                  cmsPageLayoutProvider('account').overrideWith((ref) async {
                    final base = CmsPageLayout.fallback('account');
                    return CmsPageLayout(
                      page: base.page,
                      header: base.header,
                      footer: base.footer,
                      elements: [
                        for (final element in base.elements)
                          CmsPageComponent(
                            id: element.id,
                            type: element.type,
                            enabled: element.enabled,
                            settings: {
                              ...element.settings,
                              if (element.id == 'account_menu')
                                'compact_family': false,
                            },
                          ),
                      ],
                    );
                  }),
                ],
                child: MaterialApp(
                  theme: ThemeData(platform: TargetPlatform.iOS),
                  locale: Locale(language),
                  supportedLocales: const [Locale('en'), Locale('ar')],
                  localizationsDelegates: GlobalMaterialLocalizations.delegates,
                  home: const Scaffold(
                    body: AccountScreen(),
                    bottomNavigationBar: SafeArea(child: SizedBox(height: 64)),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(
              find.byKey(const Key('account-deletion-status')),
              findsNothing,
            );
            expect(
              find.byKey(const Key('account-settings')).hitTestable(),
              findsOneWidget,
            );
            expect(find.byKey(const Key('store-privacy-policy')), findsNothing);
            for (final key in [
              'account-action-orders',
              'account-action-addresses',
              'account-action-profile',
              'account-action-support',
            ]) {
              expect(
                find.byKey(Key(key)).hitTestable(),
                findsOneWidget,
                reason: key,
              );
              expect(
                tester.getSize(find.byKey(Key(key))).height,
                greaterThanOrEqualTo(44),
                reason: key,
              );
            }
            expect(
              tester
                  .state<ScrollableState>(find.byType(Scrollable).first)
                  .position
                  .maxScrollExtent,
              0,
            );
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  viewportRotationTests(
    'Account',
    (tester, size) => tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            _SignedInRepository('customer@example.com'),
          ),
        ],
        child: const MaterialApp(home: AccountScreen()),
      ),
    ),
  );
  for (final email in [
    '',
    'guest-201000000000@no-email.invalid',
    'real@gmail.com',
  ]) {
    testWidgets('account subtitle hides placeholder email: $email', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _SignedInRepository(email),
            ),
          ],
          child: const MaterialApp(home: AccountScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Customer'), findsOneWidget);
      if (email.isNotEmpty) {
        expect(
          find.text(email),
          email == 'real@gmail.com' ? findsOneWidget : findsNothing,
        );
      }
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('legacy English guest title follows Arabic app language', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_SignedOutRepository()),
          storePrivacyProvider.overrideWithValue(
            Uri.parse('https://merchant.example/privacy'),
          ),
          storePrivacyBodyLoaderProvider.overrideWithValue((uri) async {
            expect(uri.toString(), 'https://merchant.example/privacy');
            return [];
          }),
          cmsPageLayoutProvider('account').overrideWith(
            (ref) async => CmsPageLayout.fromJson({
              'page': 'account',
              'header': {'enabled': false},
              'footer': {'enabled': false},
              'elements': [
                {
                  'id': 'account_summary',
                  'enabled': true,
                  'settings': {'guest_title': 'Sign in / Create account'},
                },
                {'id': 'account_menu', 'enabled': false},
              ],
            }),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('ar'),
          supportedLocales: [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: AccountScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الدخول / إنشاء حساب'), findsOneWidget);
    expect(find.text('Sign in / Create account'), findsNothing);
    await _openSettings(tester);
    expect(find.byKey(const Key('store-privacy-policy')), findsOneWidget);
    await tester.tap(find.byKey(const Key('store-privacy-policy')));
    expect(tester.takeException(), isNull);
  });
  for (final selected in ['orders', 'addresses', 'profile', 'support']) {
    testWidgets('account menu shows only the configured action: $selected', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_SignedOutRepository()),
            cmsPageLayoutProvider('account').overrideWith(
              (ref) async => CmsPageLayout.fromJson({
                'page': 'account',
                'header': {'enabled': false},
                'footer': {'enabled': false},
                'elements': [
                  {
                    'id': 'account_summary',
                    'enabled': true,
                    'settings': {
                      'guest_title': 'عنوان الدخول المخصص',
                      'avatar_size': 40,
                      'card_style': 'minimal',
                    },
                  },
                  {
                    'id': 'account_menu',
                    'enabled': true,
                    'settings': {
                      for (final action in [
                        'orders',
                        'addresses',
                        'profile',
                        'support',
                      ])
                        'show_$action': action == selected,
                    },
                  },
                  {'id': 'logout_button', 'enabled': true},
                ],
              }),
            ),
          ],
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: const AccountScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final action in ['orders', 'addresses', 'profile', 'support']) {
        expect(
          find.byKey(Key('account-action-$action')),
          action == selected ? findsOneWidget : findsNothing,
        );
      }
      expect(find.text('عنوان الدخول المخصص'), findsOneWidget);
      expect(find.byKey(const Key('account-sign-out')), findsNothing);
      final card = tester.widget<Card>(find.byType(Card).first);
      expect(card.elevation, 0);
      expect((card.shape! as RoundedRectangleBorder).side, BorderSide.none);
      expect(
        Directionality.of(tester.element(find.byType(AccountScreen))),
        TextDirection.rtl,
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final language in ['en', 'ar']) {
    testWidgets('builder edits reach the logout action in $language', (
      tester,
    ) async {
      await _openAccount(
        tester,
        signedIn: true,
        language: language,
        controls: AppUiControls.fromJson({
          'logout_label_en': 'Exit account',
          'logout_label_ar': 'اخرج من حسابك',
          'logout_height': 54,
          'logout_font_size': 17,
          'logout_icon_size': 22,
          'logout_padding': 23,
        }),
      );
      await _openSettings(tester);
      final action = find.byKey(const Key('account-sign-out'));
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      expect(
        find.text(language == 'ar' ? 'اخرج من حسابك' : 'Exit account'),
        findsOneWidget,
      );
      final style = tester.widget<OutlinedButton>(action).style!;
      expect(tester.getSize(action).height, 54);
      expect(style.textStyle!.resolve({})?.fontSize, 17);
      expect(style.iconSize!.resolve({}), 22);
      expect(style.padding!.resolve({})?.horizontal, 46);
      expect(tester.takeException(), isNull);
    });
  }

  for (final visible in <bool>[false, true]) {
    testWidgets('saved account email/logout and avatar settings: $visible', (
      tester,
    ) async {
      final avatar = visible ? 90.0 : 40.0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_SignedInRepository()),
            cmsPageLayoutProvider('account').overrideWith(
              (ref) async => CmsPageLayout.fromJson({
                'page': 'account',
                'header': {'enabled': false},
                'footer': {'enabled': false},
                'elements': [
                  {
                    'id': 'account_summary',
                    'enabled': true,
                    'settings': {
                      'show_email': visible,
                      'avatar_size': avatar,
                      'card_style': 'outlined',
                    },
                  },
                  {'id': 'account_menu', 'enabled': false},
                  {'id': 'logout_button', 'enabled': visible},
                ],
              }),
            ),
          ],
          child: const MaterialApp(home: AccountScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('customer@example.com'),
        visible ? findsOneWidget : findsNothing,
      );
      expect(find.byKey(const Key('account-action-orders')), findsNothing);
      final avatarBox = find
          .ancestor(
            of: find.byIcon(Icons.person_rounded),
            matching: find.byType(Container),
          )
          .first;
      expect(tester.getSize(avatarBox), Size(avatar, avatar));
      final card = tester.widget<Card>(find.byType(Card).first);
      expect(
        (card.shape! as RoundedRectangleBorder).side.style,
        BorderStyle.solid,
      );
      await _openSettings(tester);
      expect(
        find.byKey(const Key('account-sign-out')),
        visible ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'preview guest account subtitle omits the selected application name',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_SignedOutRepository()),
            previewIdentityProvider.overrideWith(
              (ref) => Stream.value({'app_name': 'كيديا ستور'}),
            ),
          ],
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: const AccountScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('تابع طلباتك وبياناتك'), findsOneWidget);
    },
    skip: !AppConfig.isCmsPreview,
  );

  testWidgets(
    'private signed-out account actions require the same auth screen',
    (WidgetTester tester) async {
      final GoRouter router = GoRouter(
        initialLocation: '/account',
        routes: <RouteBase>[
          GoRoute(
            path: '/account',
            builder: (BuildContext context, GoRouterState state) =>
                const AccountScreen(),
          ),
          GoRoute(
            path: '/auth',
            builder: (BuildContext context, GoRouterState state) =>
                const AuthScreen(),
          ),
          GoRoute(
            path: '/cart',
            builder: (BuildContext context, GoRouterState state) =>
                const SizedBox.shrink(),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_SignedOutRepository()),
            nativeAuthActionsProvider.overrideWithValue(
              IdleNativeAuthActions(),
            ),
          ],
          child: MaterialApp.router(
            locale: const Locale('ar'),
            supportedLocales: const <Locale>[Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final List<Key> entryPoints = <Key>[
        const Key('account-sign-in'),
        const Key('account-action-orders'),
        const Key('account-action-addresses'),
        const Key('account-action-profile'),
      ];
      for (final Key key in entryPoints) {
        await tester.ensureVisible(find.byKey(key));
        await tester.tap(find.byKey(key));
        await tester.pumpAndSettle();
        expect(find.byType(AuthScreen), findsOneWidget);
        expect(find.byKey(const Key('auth-email')), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('auth-close')));
        await tester.pumpAndSettle();
        expect(find.byType(AccountScreen), findsOneWidget);
      }
    },
  );

  testWidgets('signed-in account actions open their real destinations', (
    WidgetTester tester,
  ) async {
    final GoRouter router = GoRouter(
      initialLocation: '/account',
      routes: <RouteBase>[
        GoRoute(
          path: '/account',
          builder: (BuildContext context, GoRouterState state) =>
              const AccountScreen(),
        ),
        GoRoute(
          path: '/orders',
          builder: (BuildContext context, GoRouterState state) =>
              const Scaffold(body: SizedBox(key: Key('orders-destination'))),
        ),
        GoRoute(
          path: '/addresses',
          builder: (BuildContext context, GoRouterState state) =>
              const Scaffold(body: SizedBox(key: Key('addresses-destination'))),
        ),
        GoRoute(
          path: '/profile',
          builder: (BuildContext context, GoRouterState state) =>
              const Scaffold(body: SizedBox(key: Key('profile-destination'))),
        ),
        GoRoute(
          path: '/support',
          builder: (BuildContext context, GoRouterState state) =>
              const Scaffold(body: SizedBox(key: Key('support-destination'))),
        ),
        GoRoute(
          path: '/cart',
          builder: (BuildContext context, GoRouterState state) =>
              const SizedBox.shrink(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_SignedInRepository()),
        ],
        child: MaterialApp.router(
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Map<Key, Key> destinations = <Key, Key>{
      const Key('account-action-orders'): const Key('orders-destination'),
      const Key('account-action-addresses'): const Key('addresses-destination'),
      const Key('account-action-profile'): const Key('profile-destination'),
      const Key('account-action-support'): const Key('support-destination'),
    };
    for (final MapEntry<Key, Key> destination in destinations.entries) {
      router.go('/account');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(destination.key));
      await tester.pumpAndSettle();
      expect(find.byKey(destination.value), findsOneWidget);
    }
    expect(find.textContaining('الخطوة التالية'), findsNothing);
  });
}

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('account-settings')));
  await tester.pumpAndSettle();
}

Future<void> _openAccount(
  WidgetTester tester, {
  required bool signedIn,
  AppUiControls? controls,
  _TransitionAuth? auth,
  String language = 'en',
  bool flat = false,
  bool policy = true,
  double height = 780,
  double scale = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(360, height);
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/account',
    routes: [
      GoRoute(
        path: '/account',
        builder: (_, _) => const Scaffold(
          body: AccountScreen(),
          bottomNavigationBar: SafeArea(
            top: false,
            child: SizedBox(key: Key('tabs'), height: 64),
          ),
        ),
      ),
      GoRoute(
        path: '/cart',
        builder: (_, _) =>
            Scaffold(appBar: AppBar(), body: const Text('TEST CART')),
      ),
      GoRoute(
        path: '/support',
        builder: (_, _) => const CustomerSupportScreen(),
      ),
    ],
  );
  addTearDown(router.dispose);
  final base = CmsPageLayout.fallback('account');
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          signedIn ? _SignedInRepository() : _SignedOutRepository(),
        ),
        if (auth != null) authControllerProvider.overrideWith(() => auth),
        storePrivacyProvider.overrideWithValue(
          policy ? Uri.parse('https://merchant.example/privacy') : null,
        ),
        storeInformationProvider(language).overrideWith(
          (ref) async => StoreInformation(
            links: {
              for (final topic in StoreTopic.values)
                if (topic != StoreTopic.privacy)
                  topic: Uri.parse('https://merchant.example/${topic.name}'),
            },
          ),
        ),
        storePrivacyBodyLoaderProvider.overrideWithValue((_) async => []),
        telemetryRuntimeProvider.overrideWith(
          (_) async => const TelemetryRuntime(),
        ),
        cartBadgeCountProvider.overrideWithValue(0),
        cmsPageLayoutProvider('account').overrideWith(
          (_) => CmsPageLayout(
            page: base.page,
            header: base.header,
            footer: base.footer,
            settings: base.settings,
            elements: [
              for (final element in base.elements)
                if (element.id == 'account_menu')
                  CmsPageComponent(
                    id: element.id,
                    type: element.type,
                    enabled: true,
                    settings: {...element.settings, 'compact_family': flat},
                  )
                else
                  element,
            ],
          ),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: MobiShopTheme.light.copyWith(platform: TargetPlatform.android),
        locale: Locale(language),
        supportedLocales: const [Locale('en'), Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: controls == null
              ? child!
              : AppUiControlsScope(controls: controls, child: child!),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openPrivacyChoices(WidgetTester tester) async {
  final choices = find.byKey(const Key('privacy-choices'));
  await tester.ensureVisible(choices);
  await tester.tap(choices);
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('telemetry-analytics')), findsOneWidget);
}

class _SignedOutRepository implements AuthRepository {
  @override
  Future<Uri> beginSocialSignIn({
    required SocialAuthProvider provider,
    required String returnPath,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<SocialAuthCompletion> completeSocialSignIn({
    required String code,
    required String state,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<AuthIdentity> identify(String email) async {
    return AuthIdentity(email: email, isRegistered: false);
  }

  @override
  Future<AuthSession> signIn({
    required String email,
    required String password,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<AuthSession> register({
    required String email,
    required String password,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<AuthSession?> restoreSession() async => null;

  @override
  Future<void> signOut(AuthSession session) async {}
}

class _SignedInRepository extends _SignedOutRepository {
  _SignedInRepository([this.email = 'customer@example.com']);
  final String email;
  @override
  Future<AuthSession?> restoreSession() async {
    return AuthSession(
      token: 'session-token',
      expiresAt: DateTime.utc(2099),
      user: AuthUser(id: 7, email: email, displayName: 'Customer'),
    );
  }
}

class _TransitionAuth extends AuthController {
  @override
  Future<AuthSession?> build() async => null;
  void restore(AuthSession session) => state = AsyncData(session);
  void publish() => state = AsyncData(
    AuthSession(
      token: 'fixture-transition',
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
      user: const AuthUser(id: 7, email: 'fixture@example.invalid'),
    ),
  );
}
