import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/live_updates/store_change_signal.dart';
import 'package:mobishop_store_app/core/live_updates/store_change_transport.dart';
import 'package:mobishop_store_app/core/live_updates/store_live_updates.dart';

const _origin = 'https://store.example.invalid';

class _EdgeRandom implements Random {
  const _EdgeRandom({required this.upper});

  final bool upper;

  @override
  int nextInt(int max) => upper ? max - 1 : 0;

  @override
  bool nextBool() => throw UnsupportedError('Unused random method');

  @override
  double nextDouble() => throw UnsupportedError('Unused random method');
}

class _Store implements StoreChangeTransport {
  final tokens = <String?>[];
  final held = <String, Completer<void>>{};
  int failures = 0;

  @override
  Future<StoreRevisionSnapshot> readRevisions({String? sessionToken}) async {
    tokens.add(sessionToken);
    if (failures > 0) {
      failures--;
      throw StateError('Simulated offline store');
    }
    await held[sessionToken]?.future;
    return StoreRevisionSnapshot.parse(
      {
        'version': 1,
        'type': 'mobishop_store_revisions',
        'store_origin': _origin,
        'revisions': {
          'catalog': 'catalog-1',
          'stock': 'stock-1',
          if (sessionToken != null) 'orders': 'orders-1',
        },
        if (sessionToken != null) 'session_scope': 'scope-$sessionToken',
      },
      configuredOrigin: _origin,
      authenticatedRequest: sessionToken != null,
    );
  }
}

Map<String, String> _orderHint(String scope) => {
  'version': '1',
  'type': 'mobishop_store_change',
  'store_origin': _origin,
  'domains': '["orders"]',
  'revision': 'order-hint',
  'session_scope': scope,
};

void main() {
  testWidgets('foreground fallback is spread between 12 and 18 seconds', (
    tester,
  ) async {
    final early = _Store();
    final late = _Store();
    final earlyUpdates = StoreLiveUpdates(
      transport: early,
      configuredOrigin: _origin,
      currentSessionToken: () => null,
      random: const _EdgeRandom(upper: false),
    );
    final lateUpdates = StoreLiveUpdates(
      transport: late,
      configuredOrigin: _origin,
      currentSessionToken: () => null,
      random: const _EdgeRandom(upper: true),
    );
    addTearDown(earlyUpdates.dispose);
    addTearDown(lateUpdates.dispose);

    earlyUpdates.setActive(true);
    lateUpdates.setActive(true);
    await tester.pump();
    expect(early.tokens, [null]);
    expect(late.tokens, [null]);
    await tester.pump(const Duration(milliseconds: 11999));
    expect(early.tokens, hasLength(1));
    expect(late.tokens, hasLength(1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(early.tokens, hasLength(2));
    expect(late.tokens, hasLength(1));
    await tester.pump(const Duration(milliseconds: 5999));
    expect(late.tokens, hasLength(1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(late.tokens, hasLength(2));

    earlyUpdates.dispose();
    lateUpdates.dispose();
  });

  testWidgets('guest fallback polls are spread between 27 and 33 seconds', (
    tester,
  ) async {
    final early = _Store();
    final late = _Store();
    final earlyUpdates = StoreLiveUpdates(
      transport: early,
      configuredOrigin: _origin,
      currentSessionToken: () => null,
      guestPollInterval: const Duration(seconds: 30),
      random: const _EdgeRandom(upper: false),
    );
    final lateUpdates = StoreLiveUpdates(
      transport: late,
      configuredOrigin: _origin,
      currentSessionToken: () => null,
      guestPollInterval: const Duration(seconds: 30),
      random: const _EdgeRandom(upper: true),
    );
    addTearDown(earlyUpdates.dispose);
    addTearDown(lateUpdates.dispose);

    earlyUpdates.setActive(true);
    lateUpdates.setActive(true);
    await tester.pump();
    expect(early.tokens, [null]);
    expect(late.tokens, [null]);
    await tester.pump(const Duration(milliseconds: 26999));
    expect(early.tokens, hasLength(1));
    expect(late.tokens, hasLength(1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(early.tokens, hasLength(2));
    expect(late.tokens, hasLength(1));
    await tester.pump(const Duration(milliseconds: 5999));
    expect(late.tokens, hasLength(1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(late.tokens, hasLength(2));

    earlyUpdates.dispose();
    lateUpdates.dispose();
  });

  testWidgets('login and logout immediately switch the fallback interval', (
    tester,
  ) async {
    final store = _Store();
    String? token;
    final updates = StoreLiveUpdates(
      transport: store,
      configuredOrigin: _origin,
      currentSessionToken: () => token,
      guestPollInterval: const Duration(seconds: 30),
      random: const _EdgeRandom(upper: true),
    );
    addTearDown(updates.dispose);

    updates.setActive(true);
    await tester.pump(const Duration(seconds: 20));
    expect(store.tokens, [null]);

    token = 'account';
    updates.sessionChanged();
    await tester.pump();
    expect(store.tokens, [null, 'account']);
    expect(updates.sessionScope, 'scope-account');
    await tester.pump(const Duration(milliseconds: 17999));
    expect(store.tokens, [null, 'account']);
    await tester.pump(const Duration(milliseconds: 1));
    expect(store.tokens, [null, 'account', 'account']);

    token = null;
    updates.sessionChanged();
    await tester.pump();
    expect(store.tokens, [null, 'account', 'account', null]);
    expect(updates.sessionScope, isNull);
    await tester.pump(const Duration(milliseconds: 32999));
    expect(store.tokens, hasLength(4));
    await tester.pump(const Duration(milliseconds: 1));
    expect(store.tokens, [null, 'account', 'account', null, null]);

    updates.dispose();
  });

  testWidgets('only cold guests defer their first revision read', (
    tester,
  ) async {
    final early = _Store();
    final late = _Store();
    final returning = _Store();
    StoreLiveUpdates controller(
      _Store store, {
      required bool cold,
      bool upper = false,
    }) {
      final updates = StoreLiveUpdates(
        transport: store,
        configuredOrigin: _origin,
        currentSessionToken: () => null,
        canDeferInitialGuestRead: () async => cold,
        random: _EdgeRandom(upper: upper),
      );
      addTearDown(updates.dispose);
      updates.setActive(true);
      return updates;
    }

    final earlyUpdates = controller(early, cold: true);
    final lateUpdates = controller(late, cold: true, upper: true);
    final returningUpdates = controller(returning, cold: false);
    await tester.pump();
    expect(returning.tokens, [null]);
    expect(early.tokens, isEmpty);
    expect(late.tokens, isEmpty);

    await tester.pump(const Duration(milliseconds: 11999));
    expect(early.tokens, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(early.tokens, [null]);
    expect(late.tokens, isEmpty);
    await tester.pump(const Duration(milliseconds: 5999));
    expect(late.tokens, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(late.tokens, [null]);

    earlyUpdates.setActive(false);
    earlyUpdates.setActive(true);
    await tester.pump();
    expect(early.tokens, [
      null,
      null,
    ], reason: 'Resume reconciles immediately.');
    earlyUpdates.dispose();
    lateUpdates.dispose();
    returningUpdates.dispose();
  });

  testWidgets('restored authentication outruns a pending cold cache check', (
    tester,
  ) async {
    final store = _Store();
    final cacheCheck = Completer<bool>();
    String? token;
    final updates = StoreLiveUpdates(
      transport: store,
      configuredOrigin: _origin,
      currentSessionToken: () => token,
      guestPollInterval: const Duration(seconds: 30),
      canDeferInitialGuestRead: () => cacheCheck.future,
      random: const _EdgeRandom(upper: true),
    );
    addTearDown(updates.dispose);

    updates.setActive(true);
    await tester.pump();
    expect(store.tokens, isEmpty);
    token = 'restored-account';
    updates.sessionChanged();
    await tester.pump();
    expect(store.tokens, ['restored-account']);
    expect(updates.sessionScope, 'scope-restored-account');
    cacheCheck.complete(true);
    await tester.pump(const Duration(seconds: 12));
    expect(store.tokens, ['restored-account']);
    updates.dispose();
  });

  testWidgets('an unreadable cache keeps the immediate first reconciliation', (
    tester,
  ) async {
    final store = _Store();
    final updates = StoreLiveUpdates(
      transport: store,
      configuredOrigin: _origin,
      currentSessionToken: () => null,
      canDeferInitialGuestRead: () async =>
          throw StateError('Preferences are unavailable'),
    );
    addTearDown(updates.dispose);
    updates.setActive(true);
    await tester.pump();
    expect(store.tokens, [null]);
    updates.dispose();
  });

  testWidgets(
    'a stalled cache check stays within the guest fallback interval',
    (tester) async {
      final store = _Store();
      final cacheCheck = Completer<bool>();
      final updates = StoreLiveUpdates(
        transport: store,
        configuredOrigin: _origin,
        currentSessionToken: () => null,
        guestPollInterval: const Duration(seconds: 30),
        canDeferInitialGuestRead: () => cacheCheck.future,
        random: const _EdgeRandom(upper: true),
      );
      addTearDown(updates.dispose);
      updates.setActive(true);

      await tester.pump(const Duration(milliseconds: 32999));
      expect(store.tokens, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(store.tokens, [null]);
      cacheCheck.complete(false);
      await tester.pump();
      expect(store.tokens, [null]);
      updates.dispose();
    },
  );

  testWidgets('failed polls back off within the existing 60-second cap', (
    tester,
  ) async {
    final store = _Store()..failures = 2;
    final updates = StoreLiveUpdates(
      transport: store,
      configuredOrigin: _origin,
      currentSessionToken: () => null,
      random: const _EdgeRandom(upper: true),
    );
    addTearDown(updates.dispose);

    updates.setActive(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32999));
    expect(store.tokens, hasLength(1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(store.tokens, hasLength(2));
    await tester.pump(const Duration(milliseconds: 59999));
    expect(store.tokens, hasLength(2));
    await tester.pump(const Duration(milliseconds: 1));
    expect(store.tokens, hasLength(3));
    await tester.pump(const Duration(seconds: 18));
    expect(
      store.tokens,
      hasLength(4),
      reason: 'Recovery restores healthy polling.',
    );

    updates.dispose();
  });

  testWidgets(
    'guest recovery keeps the 60-second cap and resets to 30 seconds',
    (tester) async {
      final store = _Store()..failures = 2;
      final updates = StoreLiveUpdates(
        transport: store,
        configuredOrigin: _origin,
        currentSessionToken: () => null,
        guestPollInterval: const Duration(seconds: 30),
        random: const _EdgeRandom(upper: true),
      );
      addTearDown(updates.dispose);

      updates.setActive(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 59999));
      expect(store.tokens, hasLength(1));
      await tester.pump(const Duration(milliseconds: 1));
      expect(store.tokens, hasLength(2));
      await tester.pump(const Duration(milliseconds: 59999));
      expect(store.tokens, hasLength(2));
      await tester.pump(const Duration(milliseconds: 1));
      expect(store.tokens, hasLength(3));
      await tester.pump(const Duration(milliseconds: 32999));
      expect(store.tokens, hasLength(3));
      await tester.pump(const Duration(milliseconds: 1));
      expect(store.tokens, hasLength(4));

      updates.dispose();
    },
  );

  testWidgets('valid push and foreground resume verify immediately', (
    tester,
  ) async {
    final store = _Store();
    final updates = StoreLiveUpdates(
      transport: store,
      configuredOrigin: _origin,
      currentSessionToken: () => 'alice',
      guestPollInterval: const Duration(seconds: 30),
      random: const _EdgeRandom(upper: true),
    );
    final changes = <Set<StoreChangeDomain>>[];
    final events = updates.changes.listen(changes.add);
    addTearDown(updates.dispose);
    addTearDown(events.cancel);

    updates.setActive(true);
    await tester.pump();
    expect(updates.sessionScope, 'scope-alice');
    expect(store.tokens, ['alice']);
    changes.clear();

    expect(updates.acceptHint(_orderHint('scope-bob')), isFalse);
    expect(updates.acceptHint(_orderHint('scope-alice')), isTrue);
    expect(updates.acceptHint(_orderHint('scope-alice')), isFalse);
    await tester.pump(const Duration(milliseconds: 99));
    expect(store.tokens, ['alice']);
    await tester.pump(const Duration(milliseconds: 1));
    expect(store.tokens, ['alice', 'alice']);
    expect(changes, [
      {StoreChangeDomain.orders},
    ]);

    updates.setActive(false);
    expect(updates.acceptHint(_orderHint('scope-alice')), isFalse);
    await tester.pump(const Duration(minutes: 2));
    expect(store.tokens, ['alice', 'alice']);
    updates.setActive(true);
    await tester.pump();
    expect(store.tokens, ['alice', 'alice', 'alice']);

    updates.dispose();
  });

  testWidgets('an old session response does not restore its private scope', (
    tester,
  ) async {
    final oldRequest = Completer<void>();
    final store = _Store()..held['alice'] = oldRequest;
    var token = 'alice';
    final updates = StoreLiveUpdates(
      transport: store,
      configuredOrigin: _origin,
      currentSessionToken: () => token,
    );
    final changes = <Set<StoreChangeDomain>>[];
    final events = updates.changes.listen(changes.add);
    addTearDown(updates.dispose);
    addTearDown(events.cancel);

    updates.setActive(true);
    await tester.pump();
    expect(store.tokens, ['alice']);
    token = 'bob';
    updates.sessionChanged();
    expect(updates.sessionScope, isNull);
    expect(updates.acceptHint(_orderHint('scope-alice')), isFalse);
    oldRequest.complete();
    await tester.pump();

    expect(store.tokens, ['alice', 'bob']);
    expect(updates.sessionScope, 'scope-bob');
    expect(changes, [
      {
        StoreChangeDomain.catalog,
        StoreChangeDomain.stock,
        StoreChangeDomain.orders,
      },
    ]);

    updates.dispose();
  });
}
