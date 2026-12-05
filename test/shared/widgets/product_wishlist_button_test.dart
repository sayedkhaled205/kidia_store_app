import 'package:flutter/material.dart';
import 'dart:async';
import 'package:mobishop_store_app/features/account/data/network/customer_account_api_transport.dart';
import 'package:mobishop_store_app/features/wishlist/data/customer_wishlist_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/features/auth/application/auth_controller.dart';
import 'package:mobishop_store_app/features/auth/domain/entities/auth_session.dart';
import 'package:mobishop_store_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:mobishop_store_app/features/wishlist/application/wishlist_repository_provider.dart';
import 'package:mobishop_store_app/features/wishlist/domain/repositories/wishlist_repository.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_wishlist_button.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_wishlist_appearance.dart';

class _SignedOut extends AuthController {
  @override
  Future<AuthSession?> build() async => null;
}

class _Repository implements WishlistRepository {
  List<int> ids = [8];
  bool fail = false;
  bool failRead = false;
  Completer<List<int>>? pendingRead;
  Completer<void>? pendingSave;
  int writes = 0;
  @override
  Future<List<int>> loadProductIds() async {
    if (failRead) throw const WishlistStorageException('Offline');
    final pending = pendingRead;
    if (pending != null) return pending.future;
    return List.of(ids);
  }

  @override
  Future<void> saveProductIds(List<int> values) async {
    writes++;
    final pending = pendingSave;
    if (pending != null) await pending.future;
    if (fail) throw StateError('storage unavailable');
    ids = List.of(values);
  }
}

Widget _app(WishlistRepository repository, {bool mirror = false}) =>
    ProviderScope(
      overrides: [
        wishlistRepositoryProvider.overrideWithValue(repository),
        authControllerProvider.overrideWith(_SignedOut.new),
        cmsPageLayoutProvider('wishlist').overrideWithValue(
          AsyncData(
            CmsPageLayout.fromJson({
              'page': 'wishlist',
              'settings': {'wishlist_access_mode': 'guest'},
            }),
          ),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              const ProductWishlistButton(
                productId: 1,
                appearance: ProductWishlistAppearance(enabled: true),
              ),
              const ProductWishlistButton(
                productId: 2,
                appearance: ProductWishlistAppearance(enabled: true),
              ),
              if (mirror)
                const ProductWishlistButton(
                  productId: 1,
                  appearance: ProductWishlistAppearance(enabled: true),
                ),
            ],
          ),
        ),
      ),
    );
void main() {
  testWidgets(
    'a heart accepts the visible save intent before initial lookup finishes',
    (tester) async {
      final held = Completer<List<int>>();
      final repository = _Repository()
        ..ids = [1, 8]
        ..pendingRead = held;
      await tester.pumpWidget(_app(repository));
      await tester.pump();
      expect(find.byIcon(Icons.favorite_border_rounded), findsNWidgets(2));

      await tester.tap(find.byKey(const Key('product-card-wishlist-1')));
      await tester.pump();
      expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
      expect(repository.writes, 0);
      repository.pendingRead = null;
      held.complete([1, 8]);
      await tester.pumpAndSettle();
      expect(repository.ids, [1, 8]);
      expect(
        repository.writes,
        0,
        reason: 'do not unsave an existing favorite',
      );
      expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    },
  );

  testWidgets(
    'pending hearts update immediately across duplicate cards and roll back only the failed item',
    (tester) async {
      final held = Completer<void>();
      final repository = _Repository()..pendingSave = held;
      await tester.pumpWidget(_app(repository, mirror: true));
      await tester.pumpAndSettle();
      final first = find.byKey(const Key('product-card-wishlist-1'));
      final second = find.byKey(const Key('product-card-wishlist-2'));

      await tester.tap(first.first);
      await tester.pump();
      expect(find.byIcon(Icons.favorite_rounded), findsNWidgets(2));
      expect(repository.ids, [8]);
      expect(repository.writes, 1);
      expect(tester.widget<IconButton>(first.last).onPressed, isNull);

      await tester.tap(second);
      await tester.pump();
      expect(find.byIcon(Icons.favorite_rounded), findsNWidgets(3));
      expect(repository.writes, 1, reason: 'real writes still serialize');
      repository.pendingSave = null;
      held.completeError(StateError('first write failed'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
      expect(repository.ids, [2, 8]);
      expect(repository.writes, 2);
      expect(
        find.text('Unable to save your wishlist. Please try again.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('completed wishlist response replaces the optimistic heart', (
    tester,
  ) async {
    final repository = _HeldAtomicRepository();
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('product-card-wishlist-1')));
    await tester.pump();
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    expect(repository.sentIds, [1, 8]);
    // The authority returns a different set, e.g. a product was withdrawn.
    repository.response.complete([2, 8]);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('product-card-wishlist-1')),
        matching: find.byIcon(Icons.favorite_border_rounded),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('product-card-wishlist-2')),
        matching: find.byIcon(Icons.favorite_rounded),
      ),
      findsOneWidget,
    );
    expect(repository.wishlistMembership.pending, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'empty heart after a failed read preserves save intent on recovery',
    (tester) async {
      final repository = _Repository()
        ..ids = [1, 8]
        ..failRead = true;
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.favorite_border_rounded), findsNWidgets(2));
      repository.failRead = false;
      await tester.tap(find.byKey(const Key('product-card-wishlist-1')));
      await tester.pumpAndSettle();
      expect(repository.ids, [1, 8]);
      expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
      await tester.tap(find.byKey(const Key('product-card-wishlist-1')));
      await tester.pumpAndSettle();
      expect(repository.ids, [8]);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('mounted customer hearts share one transport request', (
    tester,
  ) async {
    final transport = _HeldTransport();
    final repository = CustomerWishlistRepository(transport);
    await tester.pumpWidget(_app(repository));
    await tester.pump();
    expect(transport.reads, 1);
    transport.pending.complete({
      'product_ids': [1],
    });
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'two product hearts share the mutation queue and observe removals',
    (tester) async {
      final repository = _Repository();
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();
      tester
          .widget<IconButton>(find.byKey(const Key('product-card-wishlist-1')))
          .onPressed!();
      tester
          .widget<IconButton>(find.byKey(const Key('product-card-wishlist-2')))
          .onPressed!();
      await tester.pumpAndSettle();
      expect(repository.ids, [2, 1, 8]);
      expect(find.byIcon(Icons.favorite_rounded), findsNWidgets(2));
      await repository.updateProductIds(
        (ids) => ids.where((id) => id != 1).toList(),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
      expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
    },
  );
  testWidgets('failed save preserves heart state and a later retry succeeds', (
    tester,
  ) async {
    final repository = _Repository()..fail = true;
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('product-card-wishlist-1')));
    await tester.pumpAndSettle();
    expect(repository.ids, [8]);
    expect(find.byIcon(Icons.favorite_rounded), findsNothing);
    expect(
      find.text('Unable to save your wishlist. Please try again.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    repository.fail = false;
    await tester.tap(find.byKey(const Key('product-card-wishlist-1')));
    await tester.pumpAndSettle();
    expect(repository.ids, [1, 8]);
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
  });
}

class _HeldAtomicRepository extends _Repository
    implements AtomicWishlistRepository {
  final response = Completer<List<int>>();
  List<int>? sentIds;

  @override
  Future<List<int>> updateAtomically(
    FutureOr<List<int>> Function(List<int>) update,
  ) async {
    sentIds = await update(List<int>.of(ids));
    return ids = await response.future;
  }
}

// This widget fixture must not construct a platform-bound network client.
// The real transport's platform/session guards have their own contract tests.
class _HeldTransport implements DioCustomerAccountApiTransport {
  final pending = Completer<Map<String, dynamic>>();
  int reads = 0;
  @override
  Future<Map<String, dynamic>> fetchWishlist() {
    reads++;
    return pending.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
