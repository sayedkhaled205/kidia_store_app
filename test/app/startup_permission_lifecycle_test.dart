import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobishop_store_app/app/main_shell.dart';
import 'package:mobishop_store_app/core/analytics/mobile_analytics.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/core/app_design/live_app_design.dart';
import 'package:mobishop_store_app/core/app_design/live_app_design_provider.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/core/localization/app_locale_provider.dart';
import 'package:mobishop_store_app/core/network/store_api_exception.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/home/data/home_read_session.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/auth/application/auth_controller.dart';
import 'package:mobishop_store_app/features/auth/domain/entities/auth_session.dart';
import 'package:mobishop_store_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:mobishop_store_app/features/auth/presentation/providers/native_auth_providers.dart';
import 'package:mobishop_store_app/features/account/application/account_deletion_recovery.dart';
import 'package:mobishop_store_app/core/live_updates/native_live_updates_host.dart';
import 'package:mobishop_store_app/core/live_updates/store_change_transport.dart';
import 'package:mobishop_store_app/core/live_updates/store_live_updates.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_layout.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';

class Revisions implements StoreChangeTransport {
  var calls = 0;
  @override
  Future<StoreRevisionSnapshot> readRevisions({String? sessionToken}) async {
    calls++;
    return StoreRevisionSnapshot.parse(
      {
        'version': 1,
        'type': 'mobishop_store_revisions',
        'store_origin': 'https://example.invalid',
        'revisions': {'catalog': 'one', 'stock': 'one'},
      },
      configuredOrigin: 'https://example.invalid',
      authenticatedRequest: false,
    );
  }
}

class NoAnalytics implements MobileAnalytics {
  @override
  void trackInBackground(
    String event, {
    int objectId = 0,
    String label = '',
    num value = 0,
    String currency = '',
    int orderId = 0,
    Map<String, Object?> properties = const {},
    String authToken = '',
  }) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class DesignTransport implements LiveDesignTransport {
  int calls = 0;
  @override
  Future<String?> fetch(String? etag) async {
    calls++;
    return null;
  }
}

class EmptyDesignCache implements LiveDesignCache {
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String value) async {}
}

class TestDesignNotifier extends LiveDesignNotifier {
  TestDesignNotifier(this.engine);
  final LiveAppDesign engine;
  int creations = 0;

  @override
  LiveAppDesign createEngine() {
    creations++;
    return engine;
  }
}

class _SignedOut extends AuthController {
  @override
  Future<AuthSession?> build() async => null;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
    'reading the embedded design and background events keep updates idle',
    () async {
      final transport = DesignTransport();
      final notifier = TestDesignNotifier(
        LiveAppDesign(
          transport: transport,
          cache: EmptyDesignCache(),
          platform: CommercePlatform.wooCommerce,
          origin: Uri.parse('https://example.invalid'),
        ),
      );
      final container = ProviderContainer.test(
        overrides: [liveAppDesignProvider.overrideWith(() => notifier)],
      );
      expect(container.read(liveAppDesignProvider), isNull);
      notifier.configure(false, true);
      expect(notifier.creations, 0);
      expect(transport.calls, 0);
      notifier.configure(true, false);
      notifier.configure(true, true);
      await pumpEventQueue();
      expect(notifier.creations, 1);
      expect(transport.calls, 1);
      notifier.configure(false, true);
      notifier.configure(true, true);
      await pumpEventQueue();
      expect(notifier.creations, 1);
      expect(transport.calls, 2);
    },
  );

  testWidgets(
    'resume protects Home reads while live updates and recovery still run',
    (tester) async {
      var homeReads = 0;
      var deletionRecoveryReads = 0;
      var failHome = false;
      var invalidHome = false;
      var staleHome = false;
      var failChrome = false;
      var chromeReads = 0;
      Completer<HomeLayout>? pendingHome;
      final readSession = HomeReadSession();
      HomeLayout layout(String locale) => HomeLayout(
        version: 1,
        page: 'home',
        locale: locale,
        updatedAt: DateTime(2026),
        blocks: [
          if (staleHome)
            CatalogUnavailableBlock(
              const SpacerBlock(id: 'section', enabled: true, height: 1),
            ),
        ],
      );
      final transport = Revisions();
      final designTransport = DesignTransport();
      final design = LiveAppDesign(
        transport: designTransport,
        cache: EmptyDesignCache(),
        platform: CommercePlatform.wooCommerce,
        origin: Uri.parse('https://example.invalid'),
        interval: const Duration(hours: 1),
      );
      final updates = StoreLiveUpdates(
        transport: transport,
        configuredOrigin: 'https://example.invalid',
        currentSessionToken: () => null,
        interval: const Duration(hours: 1),
        maxBackoff: const Duration(hours: 1),
      );
      addTearDown(updates.dispose);
      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) => MainShell(navigationShell: shell),
            branches: [
              for (final path in [
                '/home',
                '/categories',
                '/wishlist',
                '/account',
              ])
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: path,
                      builder: (_, _) => Consumer(
                        builder: (_, ref, _) {
                          ref.watch(homeLayoutProvider('en'));
                          return const SizedBox();
                        },
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appLocaleProvider.overrideWithValue(const Locale('en')),
            homeReadSessionProvider.overrideWithValue(readSession),
            mobileAnalyticsProvider.overrideWithValue(NoAnalytics()),
            nativeAuthConfigProvider.overrideWith(
              (ref) async => throw StateError('Unused in lifecycle fixture'),
            ),
            accountDeletionRecoveryProvider.overrideWith((ref) async {
              deletionRecoveryReads++;
              return {};
            }),
            nativeStoreLiveUpdatesProvider.overrideWithValue(updates),
            liveAppDesignProvider.overrideWith(
              () => TestDesignNotifier(design),
            ),
            cmsPageLayoutProvider.overrideWith((ref, page) async {
              chromeReads++;
              if (failChrome) throw StateError('offline fixture');
              return CmsPageLayout.fallback(page);
            }),
            homeLayoutProvider.overrideWith((ref, locale) async {
              homeReads++;
              return ref.read(homeReadSessionProvider).load(locale, () async {
                if (invalidHome) throw const FormatException('invalid fixture');
                if (failHome) {
                  throw const CatalogRepositoryException(
                    kind: StoreApiFailureKind.connection,
                    message: 'offline fixture',
                  );
                }
                return pendingHome == null
                    ? layout(locale)
                    : pendingHome.future;
              }, pause: () async {});
            }),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            builder: (_, child) => LiveAppDesignHost(
              router: router,
              child: NativeLiveUpdatesHost(child: child!),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      final initialReads = homeReads;
      final initialRevisions = transport.calls;
      final initialRecoveryReads = deletionRecoveryReads;
      expect(initialReads, 1);
      expect(initialRecoveryReads, 1);
      expect(designTransport.calls, 1);
      expect(initialRevisions, AppConfig.hasConfiguredStore ? 1 : 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(homeReads, initialReads);
      expect(transport.calls, initialRevisions);
      expect(designTransport.calls, 1);
      expect(deletionRecoveryReads, initialRecoveryReads + 1);
      Future<void> backgroundAndResume() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        await tester.pump();
      }

      await backgroundAndResume();
      expect(homeReads, initialReads);
      expect(
        transport.calls,
        AppConfig.hasConfiguredStore ? initialRevisions + 1 : 0,
      );
      expect(deletionRecoveryReads, initialRecoveryReads + 2);
      expect(designTransport.calls, 2);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MainShell)),
      );
      final home = homeLayoutProvider('en');
      Future<void> regainFocus() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        await tester.pump();
      }

      for (final stale in [true, false]) {
        failHome = !stale;
        staleHome = stale;
        container.invalidate(home);
        await tester.pump();
        await tester.pump();
        expect(container.read(home).isLoading, false);
        expect(container.read(home).hasError, false);
        expect(readSession.isStale('en'), true);
        final before = homeReads;
        failHome = false;
        staleHome = false;
        await regainFocus();
        expect(homeReads, before + 1);
        expect(container.read(home).hasError, false);
        expect(readSession.isStale('en'), false);
      }
      invalidHome = true;
      container.invalidate(home);
      await tester.pump();
      await tester.pump();
      expect(container.read(home).hasError, true);
      final invalidReads = homeReads;
      await backgroundAndResume();
      expect(homeReads, invalidReads);
      expect(container.read(home).hasError, true);
      invalidHome = false;
      pendingHome = Completer<HomeLayout>();
      container.invalidate(home);
      await tester.pump();
      final pendingReads = homeReads;
      await regainFocus();
      await backgroundAndResume();
      expect(homeReads, pendingReads);
      expect(container.read(home).isLoading, true);
      pendingHome.complete(layout('en'));
      await tester.pump();
      expect(container.read(home).isLoading, false);
      failChrome = true;
      container.invalidate(cmsPageLayoutProvider('home'));
      await tester.pump();
      await tester.pump();
      expect(container.read(cmsPageLayoutProvider('home')).hasError, true);
      final beforeChrome = chromeReads;
      failChrome = false;
      expect(container.exists(cmsPageLayoutProvider('product')), false);
      await regainFocus();
      expect(chromeReads, beforeChrome + 1);
      expect(container.exists(homeLayoutProvider('ar')), false);
      expect(container.exists(cmsPageLayoutProvider('product')), false);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  test('live revisions coalesce behind a warm Home read', () async {
    const origin = 'https://fixture.example.invalid';
    const locale = Locale('pt', 'BR');
    const tag = 'pt-BR';
    final home = homeLayoutProvider(tag);
    final layout = HomeLayout(
      version: 1,
      page: 'home',
      locale: tag,
      updatedAt: DateTime(2026),
      blocks: const [],
    );
    var revision = 1;
    var homeReads = 0;
    var pending = Completer<HomeLayout>();
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                'version': 1,
                'type': 'mobishop_store_revisions',
                'store_origin': origin,
                'revisions': {'catalog': '$revision', 'stock': '$revision'},
              },
            ),
          ),
        ),
      );
    addTearDown(dio.close);
    final container = ProviderContainer.test(
      overrides: [
        appLocaleProvider.overrideWithValue(locale),
        authControllerProvider.overrideWith(_SignedOut.new),
        nativeStoreChangeTransportProvider.overrideWithValue(
          DioStoreChangeTransport(dio: dio, storeUrl: origin),
        ),
        homeLayoutProvider.overrideWith((ref, locale) {
          homeReads++;
          return homeReads <= 2 ? pending.future : Future.value(layout);
        }),
      ],
    );
    final listener = container.listen(home, (_, _) {});
    addTearDown(listener.close);
    final updates = container.read(nativeStoreLiveUpdatesProvider);
    await container.read(authControllerProvider.future);
    final cold = container.read(home.future);
    updates.setActive(true);
    await updates.reconcile();
    await container.pump();
    expect(homeReads, 1);
    pending.complete(layout);
    await cold;
    await container.pump();
    expect(homeReads, 1, reason: 'resume must not replay a cold read');

    pending = Completer<HomeLayout>();
    container.invalidate(home);
    final warm = container.read(home.future);
    expect(container.read(home).hasValue, isTrue);
    expect(homeReads, 2);
    for (var i = 0; i < 2; i++) {
      revision++;
      await updates.reconcile();
      await container.pump();
      expect(homeReads, 2, reason: 'the current warm read must finish');
    }
    pending.complete(layout);
    await warm;
    await container.pump();
    await container.pump();
    expect(homeReads, 3, reason: 'two revisions replay only one refresh');
    expect(container.exists(homeLayoutProvider('pt')), isFalse);
  });
}
