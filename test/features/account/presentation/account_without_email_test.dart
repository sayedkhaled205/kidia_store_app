import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/account/data/network/customer_account_api_transport.dart';
import 'package:mobishop_store_app/features/account/data/repositories/customer_account_repository_impl.dart';
import 'package:mobishop_store_app/features/account/domain/repositories/customer_account_repository.dart';
import 'package:mobishop_store_app/features/account/presentation/customer_profile_screen.dart';
import 'package:mobishop_store_app/features/account/presentation/providers/customer_account_providers.dart';
import 'package:mobishop_store_app/features/account/presentation/saved_addresses_screen.dart';
import 'package:mobishop_store_app/features/auth/domain/entities/auth_session.dart';
import 'package:mobishop_store_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:mobishop_store_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final profilePage in [false, true]) {
      testWidgets('$platform: retry without email, profile=$profilePage', (
        tester,
      ) async {
        final store = _AccountApi('')
          ..failReads = 1
          ..street = '12 Test Street';
        await tester.pumpWidget(
          _app(
            platform,
            store,
            profilePage
                ? const CustomerProfileScreen()
                : const SavedAddressesScreen(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(find.text('Try again'), findsNothing);
        if (profilePage) {
          expect(find.byKey(const Key('profile-email')), findsOneWidget);
        } else {
          expect(find.textContaining('12 Test Street'), findsOneWidget);
          expect(find.text('Edit'), findsOneWidget);
        }
      });
    }

    for (final hasEmail in [false, true]) {
      final email = hasEmail ? 'test@example.org' : '';
      final name = '$platform, hasEmail=$hasEmail';
      testWidgets('$name: saved addresses', (tester) async {
        final store = _AccountApi(email);
        await tester.pumpWidget(
          _app(platform, store, const SavedAddressesScreen()),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Could not load account data. Try again.'),
          findsNothing,
        );
        expect(find.byKey(const Key('shipping-address-card')), findsOneWidget);
        expect(find.text('Add address'), findsOneWidget);
      });

      testWidgets('$name: profile reads and saves a name', (tester) async {
        final store = _AccountApi(email);
        await tester.pumpWidget(
          _app(platform, store, const CustomerProfileScreen()),
        );
        await tester.pumpAndSettle();
        expect(find.text('Could not load account details.'), findsNothing);
        final field = find.byKey(const Key('profile-email'));
        expect(tester.widget<TextFormField>(field).controller!.text, email);
        await tester.enterText(
          find.byKey(const Key('profile-display-name')),
          'Updated',
        );
        await _save(tester);
        expect(store.sent?['display_name'], 'Updated');
        expect(store.sent?.containsKey('email'), hasEmail);
        expect(find.text('Account details updated.'), findsOneWidget);
      });
    }
  }

  test('reject malformed customer data even when email is optional', () async {
    for (final profile in <Map<String, dynamic>>[
      {'id': 0, 'email': ''},
      {'id': 7},
      {'id': 7, 'email': null},
      {'id': 7, 'email': false},
    ]) {
      final store = _AccountApi('');
      store.profile
        ..clear()
        ..addAll(profile);
      await expectLater(
        CustomerAccountRepositoryImpl(store).getAccount(),
        throwsA(
          isA<CustomerAccountRepositoryException>().having(
            (e) => e.kind,
            'kind',
            CustomerAccountFailureKind.invalidResponse,
          ),
        ),
      );
    }
  });

  for (final original in ['', 'test@example.org']) {
    testWidgets('email validation when original is "$original"', (
      tester,
    ) async {
      final store = _AccountApi(original);
      await tester.pumpWidget(
        _app(TargetPlatform.android, store, const CustomerProfileScreen()),
      );
      await tester.pumpAndSettle();
      final email = find.byKey(const Key('profile-email'));
      await tester.enterText(email, original.isEmpty ? 'broken' : '');
      await _save(tester);
      expect(find.text('Enter a valid email'), findsOneWidget);
      expect(store.sent, isNull);
      await tester.enterText(email, 'new@example.org');
      await _save(tester);
      expect(store.sent?['email'], 'new@example.org');
      expect(find.text('Account details updated.'), findsOneWidget);
    });
  }
}

Future<void> _save(WidgetTester tester) async {
  final save = find.byKey(const Key('save-customer-profile'));
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  await tester.tap(save);
  await tester.pumpAndSettle();
}

Widget _app(TargetPlatform platform, _AccountApi store, Widget home) {
  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(_Auth(store)),
      customerAccountApiTransportProvider.overrideWithValue(store),
      cartBadgeCountProvider.overrideWithValue(0),
    ],
    child: MaterialApp(
      theme: ThemeData(platform: platform),
      home: home,
    ),
  );
}

class _Auth implements AuthRepository {
  _Auth(this.store);
  final _AccountApi store;

  @override
  Future<AuthSession?> restoreSession() async => AuthSession.fromJson({
    'user': store.profile,
    'token': 'local-fixture',
    'expires_at': DateTime.now()
        .toUtc()
        .add(const Duration(hours: 1))
        .toIso8601String(),
  });

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _AccountApi implements CustomerAccountApiTransport {
  _AccountApi(String email)
    : profile = {'id': 7, 'email': email, 'display_name': 'Test'};
  final Map<String, dynamic> profile;
  Map<String, String>? sent;

  int failReads = 0;
  String street = '';

  @override
  Future<Map<String, dynamic>> fetchAccount() async {
    if (failReads > 0) {
      failReads--;
      throw const CustomerAccountTransportException(
        kind: CustomerAccountTransportFailureKind.connection,
        message: 'Offline',
      );
    }
    return {
      'profile': profile,
      'billing': {'billing_address_1': street},
      'shipping': {'shipping_address_1': ''},
    };
  }

  @override
  Future<Map<String, dynamic>> fetchAddressConfig() async => {};

  @override
  Future<Map<String, dynamic>> updateProfile(Map<String, String> values) async {
    sent = values;
    profile.addAll(values);
    return {'profile': profile};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
