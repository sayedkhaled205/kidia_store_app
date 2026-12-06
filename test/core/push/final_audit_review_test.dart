import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobishop_store_app/core/analytics/installation_client_id.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/core/push/push_binding_store.dart';
import 'package:mobishop_store_app/core/push/push_bootstrap_config.dart';
import 'package:mobishop_store_app/core/push/push_messaging_client.dart';
import 'package:mobishop_store_app/core/push/push_notification_service.dart';
import 'package:mobishop_store_app/core/push/push_identity_host.dart';
import 'package:mobishop_store_app/core/push/push_checkout_attribution.dart';
import 'package:mobishop_store_app/core/push/native_push_actions_host.dart';
import 'package:mobishop_store_app/core/push/foreground_push_notice.dart';
import 'package:mobishop_store_app/features/auth/data/network/auth_api_transport.dart';
import 'package:mobishop_store_app/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:mobishop_store_app/features/auth/data/storage/auth_session_store.dart';
import 'package:mobishop_store_app/features/auth/data/storage/social_auth_pending_store.dart';
import 'package:mobishop_store_app/features/auth/domain/entities/auth_session.dart';
import 'package:mobishop_store_app/features/auth/domain/entities/auth_user.dart';
import 'package:mobishop_store_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:mobishop_store_app/features/checkout/data/network/checkout_api_transport.dart';

const _merchant = 'https://fixture.example.invalid';
final _scopeA = 'mss1_${'a' * 64}';
final _scopeB = 'mss1_${'b' * 64}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'persistent revisions survive restart and stale acknowledgment',
    () async {
      final a = PushBindingStore(_merchant);
      final first = await a.next(detach: false);
      final logout = await a.next(detach: true);
      final b = PushBindingStore(_merchant);
      final restart = await b.pendingDetach();
      expect(restart?['id'], first['id']);
      expect(restart?['proof'], first['proof']);
      expect(restart?['revision'], logout['revision']);
      await a.acknowledge(first['revision'] as int);
      expect(await b.pendingDetach(), isNotNull);
      await b.acknowledge(logout['revision'] as int);
      expect(await a.pendingDetach(), isNull);
    },
  );

  test(
    'concurrent stores reserve unique revisions for one installation',
    () async {
      final operations = await Future.wait([
        PushBindingStore(_merchant).next(detach: false),
        PushBindingStore(_merchant).next(detach: true),
        PushBindingStore(_merchant).next(detach: false),
      ]);
      expect(operations.map((e) => e['revision']).toSet(), {1, 2, 3});
      expect(operations.map((e) => e['id']).toSet(), hasLength(1));
      expect(operations.map((e) => e['proof']).toSet(), hasLength(1));
      expect(await PushBindingStore(_merchant).pendingDetach(), isNotNull);
    },
  );

  test('unknown auth never registers before restoration resolves', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.service.initialize();
    expect(h.requests, isEmpty);
    h.service.setIdentity(null);
    await _drain();
    expect(h.registers, hasLength(1));
    expect(h.registers.single.headers['X-MobiShop-Session'], isNull);
  });

  test(
    'restart delivers pending detach before registering replacement',
    () async {
      final old = await PushBindingStore(_merchant).next(detach: true);
      final h = _Harness();
      addTearDown(h.dispose);
      h.service.setIdentity('fixture-account-b');
      await _drain();
      expect(h.bindings.map((e) => _body(e)['operation']), [
        'detach',
        'register',
      ]);
      expect(h.bindings.first.headers['X-MobiShop-Session'], isNull);
      expect(
        h.registers.single.headers['X-MobiShop-Session'],
        'fixture-account-b',
      );
      expect(_body(h.bindings.first)['installation_id'], old['id']);
      expect(_body(h.registers.single)['installation_id'], old['id']);
      expect(h.service.acceptsAction({'session_scope': _scopeB}), isTrue);
      expect(await PushBindingStore(_merchant).pendingDetach(), isNull);
      final persisted = await const FlutterSecureStorage().readAll();
      expect(persisted.values.join(), isNot(contains('fixture-account-b')));
    },
  );

  test(
    'invalid detach acknowledgment leaves cleanup pending and blocks bind',
    () async {
      await PushBindingStore(_merchant).next(detach: true);
      final h = _Harness(
        onBinding: (request) async {
          return {'binding_version': 2, 'revision': -1};
        },
      );
      addTearDown(h.dispose);
      h.service.setIdentity('fixture-account-b');
      await _drain();
      expect(h.bindings, hasLength(1));
      expect(h.registers, isEmpty);
      expect(await PushBindingStore(_merchant).pendingDetach(), isNotNull);
      expect(h.service.acceptsAction({'session_scope': _scopeB}), isFalse);
    },
  );

  test(
    'late account A acknowledgment never establishes account B scope',
    () async {
      final delayed = Completer<Map<String, dynamic>>();
      final h = _Harness(
        onBinding: (request) async {
          if (request.headers['X-MobiShop-Session'] == 'fixture-account-a') {
            return delayed.future;
          }
          return _ack(request);
        },
      );
      addTearDown(h.dispose);
      h.service.setIdentity('fixture-account-a');
      await _drain();
      expect(h.registers, hasLength(1));
      h.service.setIdentity('fixture-account-b');
      delayed.complete(_ack(h.registers.first));
      await _drain();
      expect(h.service.acceptsAction({'session_scope': _scopeA}), isFalse);
      await h.service.initialize();
      await _drain();
      expect(h.registers, hasLength(2));
      expect(h.service.acceptsAction({'session_scope': _scopeB}), isTrue);
      final oldRev = _body(h.registers.first)['revision'] as int;
      final newRev = _body(h.registers.last)['revision'] as int;
      expect(newRev, greaterThan(oldRev));
    },
  );

  test('old account logout cannot detach current replacement', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    h.service.setIdentity('fixture-account-b');
    await _drain();
    final before = h.bindings.length;
    await h.service.endIdentity('fixture-account-a');
    await _drain();
    expect(h.bindings, hasLength(before));
    expect(h.service.acceptsAction({'session_scope': _scopeB}), isTrue);
  });

  test(
    'logout wins over late register acknowledgment and sends durable detach',
    () async {
      final delayed = Completer<Map<String, dynamic>>();
      final h = _Harness(
        onBinding: (request) async {
          if (request.headers['X-MobiShop-Session'] == 'fixture-account-a') {
            return delayed.future;
          }
          return _ack(request);
        },
      );
      addTearDown(h.dispose);
      h.service.setIdentity('fixture-account-a');
      await _drain();
      expect(h.registers, hasLength(1));
      await h.service.endIdentity('fixture-account-a');
      expect(await PushBindingStore(_merchant).pendingDetach(), isNotNull);
      delayed.complete(_ack(h.registers.first));
      await _drain();
      expect(h.service.acceptsAction({'session_scope': _scopeA}), isFalse);
      await h.service.initialize();
      await _drain();
      expect(h.bindings.map((r) => _body(r)['operation']), [
        'register',
        'detach',
        'register',
      ]);
      expect(h.registers.last.headers['X-MobiShop-Session'], isNull);
      expect(await PushBindingStore(_merchant).pendingDetach(), isNull);
    },
  );

  test(
    'FCM rotation keeps installation authority and advances revision',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);
      h.service.setIdentity('fixture-account-a');
      await _drain();
      h.messaging.tokens.add('fixture-rotated-fcm');
      await _drain();
      expect(h.registers, hasLength(2));
      final before = _body(h.registers.first);
      final after = _body(h.registers.last);
      expect(after['token'], 'fixture-rotated-fcm');
      expect(after['installation_id'], before['installation_id']);
      expect(after['installation_proof'], before['installation_proof']);
      expect(after['revision'] as int, greaterThan(before['revision'] as int));
    },
  );

  test(
    'valid-looking revision without registered acknowledgment never grants owner scope',
    () async {
      final h = _Harness(
        onBinding: (r) async => {..._ack(r), 'registered': false},
      );
      addTearDown(h.dispose);
      h.service.setIdentity('fixture-account-a');
      await _drain();
      expect(h.registers, hasLength(1));
      expect(h.service.acceptsAction({'session_scope': _scopeA}), isFalse);
    },
  );

  test('unpersisted installation proof never leaves the device', () async {
    final h = _Harness(storage: _SilentWriteStorage());
    addTearDown(h.dispose);
    h.service.setIdentity('fixture-account-a');
    await _drain();
    expect(
      h.bindings,
      isEmpty,
      reason:
          'A silently lost secure write cannot authorize an unrecoverable server binding.',
    );
  });

  for (final endpoint in [
    'https://foreign.example.invalid/wp-json/mobishop/v1/push/devices',
    '$_merchant/wp-json/mobishop/v1/push/devices?next=elsewhere',
    '$_merchant/wp-json/mobishop/v1/push/events',
  ]) {
    test('credential boundary rejects $endpoint', () async {
      final h = _Harness(registrationUrl: endpoint);
      addTearDown(h.dispose);
      h.service.setIdentity('fixture-account-a');
      await _drain();
      expect(h.bindings, isEmpty);
      expect(
        h.requests.where((r) => r.headers.containsKey('X-MobiShop-Session')),
        isEmpty,
      );
    });
  }

  test(
    'binding posts explicitly disable redirects even on permissive Dio',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);
      h.service.setIdentity('fixture-account-a');
      await _drain();
      expect(h.registers.single.followRedirects, isFalse);
      expect(h.registers.single.maxRedirects, 0);
      expect(
        h.requests
            .where((r) => r.method == 'GET')
            .single
            .headers['X-MobiShop-Session'],
        isNull,
      );
    },
  );

  test(
    'stale targeted opened message does not attribute the new account',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);
      h.service.setIdentity('fixture-account-b');
      await _drain();
      final opened = <Map<String, dynamic>>[];
      final subscription = h.service.openedActions.listen(opened.add);
      addTearDown(subscription.cancel);
      h.messaging.opened.add(
        RemoteMessage(
          data: {
            'notification_id': 'fixture-stale-a',
            'session_scope': _scopeA,
            'destination': 'cart',
          },
        ),
      );
      await _drain();
      expect(opened, isEmpty);
      expect(
        h.events,
        isEmpty,
        reason:
            'Rejected scope must not create opened evidence for a replacement account.',
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('mobishop_push_click_$_merchant'), isNull);
    },
  );

  test('broadcast remains available after local logout', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    h.service.setIdentity('fixture-account-a');
    await _drain();
    await h.service.endIdentity('fixture-account-a');
    await _drain();
    expect(h.service.acceptsAction({'session_scope': _scopeA}), isFalse);
    expect(h.service.acceptsAction({'destination': 'home'}), isTrue);
    final opened = <Map<String, dynamic>>[];
    final subscription = h.service.openedActions.listen(opened.add);
    addTearDown(subscription.cancel);
    h.messaging.opened.add(const RemoteMessage(data: {'destination': 'home'}));
    await _drain();
    expect(opened, hasLength(1));
  });

  test(
    'cold-start targeted notification waits for the same restored owner acknowledgment',
    () async {
      final h = _Harness(
        initialMessage: RemoteMessage(
          data: {
            'notification_id': 'fixture-cold-b',
            'session_scope': _scopeB,
            'destination': 'cart',
          },
        ),
      );
      addTearDown(h.dispose);
      final opened = <Map<String, dynamic>>[];
      final subscription = h.service.openedActions.listen(opened.add);
      addTearDown(subscription.cancel);
      h.service.setIdentity('fixture-account-b');
      await _drain();
      expect(h.service.acceptsAction({'session_scope': _scopeB}), isTrue);
      expect(
        opened,
        hasLength(1),
        reason:
            'A legitimate notification that launched the app cannot be lost before its owner bind resolves.',
      );
      expect(opened.single['notification_id'], 'fixture-cold-b');
    },
  );

  test(
    'durable detach can finish even when notification permission is denied',
    () async {
      await PushBindingStore(_merchant).next(detach: true);
      final h = _Harness(permission: false);
      addTearDown(h.dispose);
      h.service.setIdentity(null);
      await _drain();
      expect(
        h.bindings.map((r) => _body(r)['operation']),
        ['detach'],
        reason:
            'Removing a prior customer binding uses installation authority and must not require notification permission.',
      );
      expect(await PushBindingStore(_merchant).pendingDetach(), isNull);
      expect(h.registers, isEmpty);
    },
  );

  test(
    'denied notification permission does not suppress retry of failed detach',
    () async {
      final h = _Harness(retryBase: const Duration(milliseconds: 20));
      addTearDown(h.dispose);
      h.service.setIdentity('fixture-account-a');
      await _drain();
      expect(h.registers, hasLength(1));
      h.messaging.permission = false;
      h.service.didChangeAppLifecycleState(AppLifecycleState.paused);
      h.service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await _drain();
      expect(h.messaging.permissionChecks, 2);
      h.detachFailures = 1;
      await h.service.endIdentity('fixture-account-a');
      await _drain();
      expect(
        h.bindings.where((r) => _body(r)['operation'] == 'detach').length,
        greaterThanOrEqualTo(2),
        reason:
            'A transport failure must retry the durable detach even when the user denied notification permission.',
      );
      expect(await PushBindingStore(_merchant).pendingDetach(), isNull);
      expect(
        h.registers,
        hasLength(1),
        reason:
            'Denied permission must not register a new token during cleanup retry.',
      );
    },
  );

  test(
    'client ID migration keeps existing analytics identity and isolates second merchant',
    () async {
      SharedPreferences.setMockInitialValues({
        'mobishop_mobile_analytics_client_v1': 'analytics-client-fixture',
        'mobishop_push_client_id': 'push-client-fixture',
      });
      final results = await Future.wait(
        List.generate(8, (_) => InstallationClientId.load(_merchant)),
      );
      expect(results.toSet(), {'analytics-client-fixture'});
      final other = await InstallationClientId.load(
        'https://other.example.invalid',
      );
      expect(other, isNot('analytics-client-fixture'));
      expect(other, isNot('push-client-fixture'));
      expect(await InstallationClientId.load('$_merchant/'), results.first);
    },
  );

  test('push-only legacy client ID is retained for future cart join', () async {
    SharedPreferences.setMockInitialValues({
      'mobishop_push_client_id': 'legacy-push-fixture',
    });
    expect(await InstallationClientId.load(_merchant), 'legacy-push-fixture');
  });

  test(
    'logout delayed by push persistence cannot erase a replacement auth session',
    () async {
      final storage = _GateDetachStorage();
      final h = _Harness(storage: storage);
      addTearDown(h.dispose);
      final accountA = _session('fixture-account-a', 7);
      final accountB = _session('fixture-account-b', 8);
      final authStore = MemoryAuthSessionStore();
      await authStore.write(accountA);
      final transport = _AuthTransport(accountA);
      final repository = AuthRepositoryImpl(
        transport: transport,
        sessionStore: authStore,
        socialPendingStore: MemorySocialAuthPendingStore(),
      );
      final container = ProviderContainer(
        overrides: [
          authSessionStoreProvider.overrideWithValue(authStore),
          authRepositoryProvider.overrideWithValue(repository),
          pushNotificationServiceProvider.overrideWithValue(h.service),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authControllerProvider.future);
      h.service.setIdentity(accountA.token);
      await _drain();
      final controller = container.read(authControllerProvider.notifier);
      final logout = controller.signOut();
      await storage.started.future;
      await authStore.write(accountB);
      controller.acceptNativeSession(accountB);
      h.service.setIdentity(accountB.token);
      storage.release.complete();
      await logout;
      expect(
        (await authStore.read())?.token,
        accountB.token,
        reason:
            'A late logout of A must not delete B after the new push-persistence await.',
      );
      expect(
        container.read(authControllerProvider).value?.token,
        accountB.token,
      );
      expect(transport.revoked, [accountA.token]);
    },
  );

  test(
    'attribution audit: scoped open belongs to checkout A but not B or guest',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);
      h.service.setIdentity('fixture-account-a');
      await _drain();
      h.messaging.opened.add(
        RemoteMessage(
          data: {
            'notification_id': 'fixture-scoped-campaign-a',
            'session_scope': _scopeA,
            'destination': 'cart',
          },
        ),
      );
      await _drain();
      expect(
        h.events.where((r) => _body(r)['event'] == 'opened'),
        hasLength(1),
      );
      final client = _body(h.registers.first)['client_id'];
      final checkoutA = await _mockCheckout('fixture-account-a');
      h.service.setIdentity('fixture-account-b');
      await _drain();
      final checkoutB = await _mockCheckout('fixture-account-b');
      final checkoutGuest = await _mockCheckout(null);
      expect(checkoutA.headers['X-MobiShop-Session'], 'fixture-account-a');
      expect(
        checkoutA.headers['X-MobiShop-Push-Client'],
        client,
        reason:
            'An accepted scoped open must reach the existing server order attribution hook.',
      );
      expect(checkoutB.headers['X-MobiShop-Push-Client'], isNull);
      expect(checkoutGuest.headers['X-MobiShop-Push-Client'], isNull);
    },
    skip: !AppConfig.hasConfiguredStore,
  );

  test(
    'attribution audit: old anonymous marker cannot expose newer scoped campaign to B',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);
      h.service.setIdentity(null);
      await _drain();
      h.messaging.opened.add(
        const RemoteMessage(
          data: {
            'notification_id': 'fixture-anonymous-campaign',
            'destination': 'home',
          },
        ),
      );
      await _drain();
      final guestBefore = await _mockCheckout(null);
      expect(guestBefore.headers['X-MobiShop-Push-Client'], isNotNull);
      h.service.setIdentity('fixture-account-a');
      await _drain();
      h.messaging.opened.add(
        RemoteMessage(
          data: {
            'notification_id': 'fixture-newer-scoped-campaign-a',
            'session_scope': _scopeA,
            'destination': 'cart',
          },
        ),
      );
      await _drain();
      expect(
        h.events.where((r) => _body(r)['event'] == 'opened'),
        hasLength(2),
      );
      h.service.setIdentity('fixture-account-b');
      await _drain();
      final checkoutB = await _mockCheckout('fixture-account-b');
      final guestAfter = await _mockCheckout(null);
      expect(
        checkoutB.headers['X-MobiShop-Push-Client'],
        isNull,
        reason:
            'The server selects latest opened by client hash: an old public marker must not authorize attribution to A latest campaign for B.',
      );
      expect(guestAfter.headers['X-MobiShop-Push-Client'], isNull);
    },
    skip: !AppConfig.hasConfiguredStore,
  );

  test(
    'attribution audit: legacy ownerless marker works only for guest checkout',
    () async {
      SharedPreferences.setMockInitialValues({
        'mobishop_push_client_id': 'legacy-attribution-fixture',
        'mobishop_push_click_$_merchant': DateTime.now().millisecondsSinceEpoch,
        'mobishop_push_click_${_merchant}_client': 'legacy-attribution-fixture',
      });
      final guest = await _mockCheckout(null);
      final signedIn = await _mockCheckout('fixture-account-a');
      expect(
        guest.headers['X-MobiShop-Push-Client'],
        'legacy-attribution-fixture',
      );
      expect(
        signedIn.headers['X-MobiShop-Push-Client'],
        isNull,
        reason: 'A legacy marker does not prove a current customer owner.',
      );
    },
    skip: !AppConfig.hasConfiguredStore,
  );

  test(
    'attribution audit: scoped marker persists fingerprint and never the raw credential',
    () async {
      const credential = 'fixture-private-credential-do-not-persist';
      SharedPreferences.setMockInitialValues({
        'mobishop_push_client_id': 'privacy-fixture-client',
      });
      await PushCheckoutAttribution.opened(
        Uri.parse('$_merchant/wp-json/mobishop/v1/push/events'),
        sessionToken: credential,
      );
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('mobishop_push_click_${_merchant}_v2');
      expect(raw, isNotNull);
      final record = jsonDecode(raw!) as Map;
      expect(record['owner'], matches(RegExp(r'^[a-f0-9]{64}$')));
      expect(record['client'], 'privacy-fixture-client');
      expect(record['clicked'], isA<int>());
      final allValues = jsonEncode({
        for (final key in prefs.getKeys()) key: prefs.get(key),
      });
      expect(allValues, isNot(contains(credential)));
      final checkout = await _mockCheckout(credential);
      expect(
        checkout.headers['X-MobiShop-Push-Client'],
        'privacy-fixture-client',
      );
      expect(checkout.headers['X-MobiShop-Session'], credential);
    },
    skip: !AppConfig.hasConfiguredStore,
  );

  test(
    'attribution audit: corrupt v2 marker fails closed instead of reviving old anonymous marker',
    () async {
      for (final invalid in [
        '{invalid-json',
        '[]',
        jsonEncode({
          'owner': 'guest',
          'client': 'corrupt-fixture-client',
          'clicked': 'not-a-time',
        }),
        jsonEncode({
          'owner': null,
          'client': 'corrupt-fixture-client',
          'clicked': DateTime.now().millisecondsSinceEpoch,
        }),
      ]) {
        SharedPreferences.setMockInitialValues({
          'mobishop_push_client_id': 'corrupt-fixture-client',
          'mobishop_push_click_$_merchant':
              DateTime.now().millisecondsSinceEpoch,
          'mobishop_push_click_${_merchant}_client': 'corrupt-fixture-client',
          'mobishop_push_click_${_merchant}_v2': invalid,
        });
        final guest = await _mockCheckout(null);
        final customer = await _mockCheckout('fixture-account-a');
        expect(guest.headers['X-MobiShop-Push-Client'], isNull);
        expect(customer.headers['X-MobiShop-Push-Client'], isNull);
        expect(customer.headers['X-MobiShop-Session'], 'fixture-account-a');
      }
    },
    skip: !AppConfig.hasConfiguredStore,
  );

  testWidgets(
    'host rejects a previously accepted notice queued across account switch',
    (tester) async {
      final h = _Harness();
      final notices = StreamController<ForegroundPushNotice>.broadcast();
      final router = _router();
      addTearDown(h.dispose);
      addTearDown(notices.close);
      addTearDown(router.dispose);
      await tester.runAsync(() async {
        h.service.setIdentity('fixture-account-a');
        await _drain();
      });
      expect(h.service.acceptsAction({'session_scope': _scopeA}), isTrue);
      h.service.didChangeAppLifecycleState(AppLifecycleState.paused);
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => NativePushActionsHost(
            router: router,
            service: h.service,
            openedActions: const Stream.empty(),
            foregroundNotices: notices.stream,
            child: child!,
          ),
        ),
      );
      notices.add(
        ForegroundPushNotice(
          title: 'Private account A notice',
          body: 'Fixture only',
          data: {'session_scope': _scopeA, 'destination': 'cart'},
        ),
      );
      // The service already accepted A when enqueuing; the async host subscriber
      // receives it only after this immediate identity transition.
      h.service.setIdentity('fixture-account-b');
      await tester.pump();
      final staleNoticeCount = find
          .text('Private account A notice')
          .evaluate()
          .length;
      expect(router.routeInformationProvider.value.uri.path, '/');
      await tester.pumpWidget(const SizedBox.shrink());
      expect(
        staleNoticeCount,
        0,
        reason:
            'A queued notice from account A must not display after the account switch.',
      );
    },
  );

  testWidgets(
    'host rechecks cold pending action after identity changes during first frame',
    (tester) async {
      final h = _Harness();
      final router = _router();
      addTearDown(h.dispose);
      addTearDown(router.dispose);
      await tester.runAsync(() async {
        h.service.setIdentity('fixture-account-a');
        await _drain();
      });
      h.service.didChangeAppLifecycleState(AppLifecycleState.paused);
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => NativePushActionsHost(
            router: router,
            service: h.service,
            openedActions: const Stream.empty(),
            pendingAction: {'session_scope': _scopeA, 'destination': 'cart'},
            child: Builder(
              builder: (context) {
                h.service.setIdentity('fixture-account-b');
                return child!;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      expect(router.routeInformationProvider.value.uri.path, '/');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'identity bridge mounting cannot synchronously rebuild notice ancestor',
    (tester) async {
      final h = _Harness();
      final router = _router();
      final notices = StreamController<ForegroundPushNotice>.broadcast();
      final mountIdentity = ValueNotifier<bool>(false);
      final accountB = _session('fixture-account-b', 8);
      final authStore = MemoryAuthSessionStore()..value = accountB;
      final container = ProviderContainer(
        overrides: [
          authSessionStoreProvider.overrideWithValue(authStore),
          authRepositoryProvider.overrideWithValue(
            AuthRepositoryImpl(
              transport: _AuthTransport(accountB),
              sessionStore: authStore,
              socialPendingStore: MemorySocialAuthPendingStore(),
            ),
          ),
          pushNotificationServiceProvider.overrideWithValue(h.service),
        ],
      );
      addTearDown(h.dispose);
      addTearDown(router.dispose);
      addTearDown(notices.close);
      addTearDown(mountIdentity.dispose);
      addTearDown(container.dispose);
      await tester.runAsync(() async {
        await container.read(authControllerProvider.future);
        h.service.setIdentity('fixture-account-a');
        await _drain();
      });
      h.service.didChangeAppLifecycleState(AppLifecycleState.paused);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            builder: (context, child) => NativePushActionsHost(
              service: h.service,
              router: router,
              openedActions: const Stream.empty(),
              foregroundNotices: notices.stream,
              child: ValueListenableBuilder<bool>(
                valueListenable: mountIdentity,
                builder: (context, show, _) =>
                    show ? PushIdentityHost(child: child!) : child!,
              ),
            ),
          ),
        ),
      );
      notices.add(
        ForegroundPushNotice(
          title: 'Account A notice before bridge',
          body: 'Fixture',
          data: {'session_scope': _scopeA, 'destination': 'cart'},
        ),
      );
      await tester.pump();
      expect(find.text('Account A notice before bridge'), findsOneWidget);
      mountIdentity.value = true;
      await tester.pump();
      final error = tester.takeException();
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      expect(
        error,
        isNull,
        reason:
            'PushIdentityHost must not notify an ancestor to setState during its own build.',
      );
    },
  );
}

GoRouter _router() => GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (_, _) => const Scaffold(body: Text('Fixture home')),
    ),
    GoRoute(
      path: '/cart',
      builder: (_, _) => const Scaffold(body: Text('Fixture cart')),
    ),
  ],
);

Future<RequestOptions> _mockCheckout(String? credential) async {
  late RequestOptions captured;
  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          captured = request;
          handler.resolve(
            Response(
              requestOptions: request,
              statusCode: 200,
              data: {'order_id': 7},
            ),
          );
        },
      ),
    );
  try {
    final transport = StoreApiCheckoutTransport(
      storeUri: Uri.parse(_merchant),
      dio: dio,
      authTokenReader: credential == null ? null : () => credential,
    );
    await transport.placeOrder(
      cartToken: 'fixture-cart',
      idempotencyKey: 'fixture-key',
      body: const {},
    );
    return captured;
  } finally {
    dio.close();
  }
}

Map<String, dynamic> _body(RequestOptions request) =>
    Map<String, dynamic>.from(request.data as Map);

Map<String, dynamic> _ack(RequestOptions request) => {
  'binding_version': 2,
  'registered': _body(request)['operation'] == 'register',
  'revision': _body(request)['revision'],
  'session_scope': request.headers['X-MobiShop-Session'] == 'fixture-account-a'
      ? _scopeA
      : request.headers['X-MobiShop-Session'] == 'fixture-account-b'
      ? _scopeB
      : '',
};

class _Harness {
  _Harness({
    String registrationUrl = '$_merchant/wp-json/mobishop/v1/push/devices',
    FlutterSecureStorage? storage,
    RemoteMessage? initialMessage,
    bool permission = true,
    Duration retryBase = const Duration(seconds: 5),
    Future<Map<String, dynamic>> Function(RequestOptions)? onBinding,
  }) {
    messaging.initialMessage = initialMessage;
    messaging.permission = permission;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) async {
          requests.add(request);
          if (request.method == 'GET') {
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: {
                  'enabled': true,
                  'clientReady': true,
                  'registrationUrl': registrationUrl,
                  'eventsUrl': '$_merchant/wp-json/mobishop/v1/push/events',
                  'firebaseOptions': {
                    'apiKey': 'fixture-public-key',
                    'appId': '1:123:android:fixture',
                    'projectId': 'fixture-store',
                    'messagingSenderId': '123',
                  },
                },
              ),
            );
            return;
          }
          if (request.uri.path.endsWith('/devices')) {
            bindings.add(request);
            if (_body(request)['operation'] == 'detach' && detachFailures > 0) {
              detachFailures--;
              handler.reject(
                DioException(
                  requestOptions: request,
                  type: DioExceptionType.badResponse,
                  response: Response(requestOptions: request, statusCode: 503),
                ),
              );
              return;
            }
            final response =
                await (onBinding?.call(request) ?? Future.value(_ack(request)));
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: response,
              ),
            );
          } else {
            events.add(request);
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: {'ok': true},
              ),
            );
          }
        },
      ),
    );
    service = PushNotificationService.forTesting(
      dio: dio,
      messaging: messaging,
      configUrl: 'https://central.example.invalid/push/config',
      merchantUrl: _merchant,
      bindingStore: PushBindingStore(_merchant, storage: storage),
      retryBase: retryBase,
    );
  }
  final dio = Dio(BaseOptions(followRedirects: true));
  final messaging = _Messaging();
  final requests = <RequestOptions>[];
  final bindings = <RequestOptions>[];
  final events = <RequestOptions>[];
  int detachFailures = 0;
  List<RequestOptions> get registers =>
      bindings.where((r) => _body(r)['operation'] == 'register').toList();
  late final PushNotificationService service;
  Future<void> dispose() async {
    await service.dispose();
    await messaging.dispose();
    dio.close();
  }
}

class _Messaging implements PushMessagingClient {
  final tokens = StreamController<String>.broadcast();
  final foreground = StreamController<RemoteMessage>.broadcast();
  final opened = StreamController<RemoteMessage>.broadcast();
  RemoteMessage? initialMessage;
  bool permission = true;
  int permissionChecks = 0;
  @override
  Future<void> configure(FirebaseClientOptions options) async {}
  @override
  Future<bool> requestPermission() async {
    permissionChecks++;
    return permission;
  }

  @override
  Future<String?> getToken(String platform) async => 'fixture-fcm-token';
  @override
  Stream<String> get tokenRefreshes => tokens.stream;
  @override
  Stream<RemoteMessage> get messages => foreground.stream;
  @override
  Stream<RemoteMessage> get openedMessages => opened.stream;
  @override
  Future<RemoteMessage?> getInitialMessage() async => initialMessage;
  Future<void> dispose() async {
    await tokens.close();
    await foreground.close();
    await opened.close();
  }
}

class _SilentWriteStorage extends FlutterSecureStorage {
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {}
}

class _GateDetachStorage extends FlutterSecureStorage {
  final started = Completer<void>();
  final release = Completer<void>();
  bool gated = false;
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (!gated &&
        value != null &&
        (jsonDecode(value) as Map)['detach'] == true) {
      gated = true;
      started.complete();
      await release.future;
    }
    await super.write(
      key: key,
      value: value,
      aOptions: aOptions,
      iOptions: iOptions,
    );
  }
}

AuthSession _session(String token, int id) => AuthSession(
  token: token,
  expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
  user: AuthUser(id: id, email: 'fixture$id@example.invalid'),
);

class _AuthTransport implements AuthApiTransport {
  _AuthTransport(this.account);
  final AuthSession account;
  final revoked = <String>[];
  @override
  Future<AuthUser> currentUser(String token) async => account.user;
  @override
  Future<void> signOut(String token) async => revoked.add(token);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _drain() async {
  for (var i = 0; i < 80; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}
