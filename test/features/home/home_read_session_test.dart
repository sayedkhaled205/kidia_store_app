import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/home/data/home_read_session.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_layout.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/core/network/store_api_exception.dart';
import 'package:mobishop_store_app/core/app_design/app_design_providers58.dart';
import 'package:mobishop_store_app/features/home/domain/repositories/home_repository.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';

void main() {
  HomeLayout home() => HomeLayout(
    version: 1,
    page: 'home',
    locale: 'ar',
    updatedAt: DateTime(2026),
    blocks: [],
  );
  const connection = CatalogRepositoryException(
    kind: StoreApiFailureKind.connection,
    message: 'offline',
  );
  const unauthorized = CatalogRepositoryException(
    kind: StoreApiFailureKind.unauthorized,
    message: 'denied',
  );
  test(
    'retry initial transient read once, then retain real content on refresh failure',
    () async {
      final session = HomeReadSession();
      final layout = home();
      var calls = 0;
      expect(
        await session.load('ar', () async {
          if (++calls == 1) throw connection;
          return layout;
        }, pause: () async {}),
        same(layout),
      );
      expect(calls, 2);
      expect(session.isStale('ar'), false);
      expect(
        await session.load(
          'ar',
          () async => throw connection,
          pause: () async {},
        ),
        same(layout),
      );
      expect(session.isStale('ar'), true);
      await session.load('ar', () async => layout);
      expect(session.isStale('ar'), false);
    },
  );
  test('never invent first-load content or reuse another locale', () async {
    final session = HomeReadSession();
    await session.load('ar', () async => home());
    await expectLater(
      session.load('en', () async => throw connection, pause: () async {}),
      throwsA(same(connection)),
    );
  });
  for (final olderFails in [false, true]) {
    test(
      olderFails
          ? 'late failure cannot evict a newer read'
          : 'late success cannot overwrite a newer read',
      () async {
        final session = HomeReadSession();
        final layout = home();
        final older = Completer<HomeLayout>();
        final oldRead = session.load('ar', () => older.future);
        final oldResult = olderFails
            ? expectLater(oldRead, throwsA(same(unauthorized)))
            : expectLater(oldRead, completes);

        await session.load('ar', () async => layout);
        if (olderFails) {
          older.completeError(unauthorized);
        } else {
          older.complete(home());
        }
        await oldResult;
        expect(
          await session.load(
            'ar',
            () async => throw connection,
            pause: () async {},
          ),
          same(layout),
        );
        expect(session.isStale('ar'), isTrue);
      },
    );
  }

  test('a superseded read cannot retry after its backoff', () async {
    final session = HomeReadSession();
    final backoffStarted = Completer<void>();
    final backoff = Completer<void>();
    var calls = 0;
    final oldResult = expectLater(
      session.load(
        'ar',
        () async {
          if (++calls == 1) throw connection;
          return home();
        },
        pause: () {
          backoffStarted.complete();
          return backoff.future;
        },
      ),
      throwsA(same(connection)),
    );
    await backoffStarted.future;
    final newer = home();
    await session.load('ar', () async => newer);
    backoff.complete();
    await oldResult;
    expect(calls, 1);
    expect(session.isStale('ar'), isFalse);
  });

  test(
    'a disposed read cannot clear the scoped cache even without a newer request',
    () async {
      final session = HomeReadSession();
      final layout = home();
      await session.load('ar', () async => layout);
      var active = true;
      final pending = Completer<HomeLayout>();
      final result = expectLater(
        session.load('ar', () => pending.future, isActive: () => active),
        throwsA(same(unauthorized)),
      );
      active = false;
      pending.completeError(unauthorized);
      await result;
      expect(
        await session.load(
          'ar',
          () async => throw connection,
          pause: () async {},
        ),
        same(layout),
      );
    },
  );

  test('legacy Home progress does not initialize the catalog', () {
    final container = ProviderContainer(
      overrides: [
        portableAppDesign58Provider.overrideWithValue(null),
        catalogRepositoryProvider.overrideWith(
          (_) => throw StateError('legacy progress must not access catalog'),
        ),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(homeLayoutProgressProvider('ar')).value, isNull);
  });

  testWidgets(
    'terminal Home does not automatically retry, explicit retry still works',
    (tester) async {
      final session = HomeReadSession();
      final layout = home();
      var calls = 0;
      final container = ProviderContainer(
        overrides: [
          portableAppDesign58Provider.overrideWithValue(null),
          homeReadSessionProvider.overrideWithValue(session),
          homeRepositoryProvider.overrideWithValue(
            _HomeRepository(() async {
              if (++calls == 1) throw unauthorized;
              return layout;
            }),
          ),
        ],
      );
      final provider = homeLayoutProvider('ar');
      final subscription = container.listen(provider, (_, _) {});
      try {
        await tester.pump();
        expect(container.read(provider).error, same(unauthorized));
        expect(container.read(provider).isLoading, isFalse);
        await tester.pump(const Duration(minutes: 2));
        expect(calls, 1);
        expect(container.read(provider).error, same(unauthorized));

        final next = container.refresh(provider.future);
        await tester.pump();
        expect(await next, same(layout));
        expect(calls, 2);
      } finally {
        subscription.close();
        container.dispose();
      }
    },
  );

  test(
    'authorization failure is not retried or concealed with cached content',
    () async {
      final session = HomeReadSession();
      await session.load('ar', () async => home());
      var calls = 0;
      await expectLater(
        session.load('ar', () async {
          calls++;
          throw unauthorized;
        }),
        throwsA(same(unauthorized)),
      );
      expect(calls, 1);
      expect(session.isStale('ar'), false);
      await expectLater(
        session.load('ar', () async => throw connection, pause: () async {}),
        throwsA(same(connection)),
      );
    },
  );
}

class _HomeRepository implements HomeRepository {
  const _HomeRepository(this.load);
  final Future<HomeLayout> Function() load;

  @override
  Future<HomeLayout> getHomeLayout({required String locale}) => load();
}
