import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/live_updates/native_live_updates_host.dart';
import 'package:mobishop_store_app/core/live_updates/store_change_bus.dart';
import 'package:mobishop_store_app/core/live_updates/store_change_transport.dart';
import 'package:mobishop_store_app/core/localization/app_locale_provider.dart';
import 'package:mobishop_store_app/features/auth/application/auth_controller.dart';
import 'package:mobishop_store_app/features/auth/domain/entities/auth_session.dart';
import 'package:mobishop_store_app/features/auth/domain/entities/auth_user.dart';
import 'package:mobishop_store_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:mobishop_store_app/features/cart/data/models/cart_model.dart';
import 'package:mobishop_store_app/features/cart/presentation/controllers/cart_controller.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_layout.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/cart/data/cart_test_fixture.dart';

class _Shopper extends AuthController {
  _Shopper(this.signedIn);
  final bool signedIn;
  @override
  Future<AuthSession?> build() async => !signedIn
      ? null
      : AuthSession(
          token: 'fixture',
          expiresAt: DateTime.utc(2099),
          user: const AuthUser(id: 4, email: 'guest@example.invalid'),
        );
}

class _Cart extends CartController {
  _Cart(this.empty);
  final bool empty;
  int refreshes = 0;
  @override
  Future<CartViewState> build() async {
    final data = cartJsonFixture(itemsCount: empty ? 0 : 1);
    if (empty) {
      for (final field in ['items', 'coupons', 'errors']) {
        data[field] = <dynamic>[];
      }
    }
    return CartViewState(cart: CartModel.fromJson(data).toEntity());
  }

  @override
  Future<void> refreshCart() async {
    refreshes++;
  }
}

const _origin = 'https://fixture.example.invalid';

Dio _revisionClient(int Function() stock, int Function() catalog) {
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
              'store_origin': _origin,
              'revisions': {'stock': '${stock()}', 'catalog': '${catalog()}'},
            },
          ),
        ),
      ),
    );
  addTearDown(dio.close);
  return dio;
}

void main() {
  test('hidden Home remembers a stock burst during its first read', () async {
    SharedPreferences.setMockInitialValues({});
    var stock = 1;
    final dio = _revisionClient(() => stock, () => 1);
    final cold = Completer<HomeLayout>();
    var reads = 0;
    final container = ProviderContainer.test(
      overrides: [
        appLocaleProvider.overrideWithValue(const Locale('en')),
        authControllerProvider.overrideWith(() => _Shopper(false)),
        nativeStoreChangeTransportProvider.overrideWithValue(
          DioStoreChangeTransport(dio: dio, storeUrl: _origin),
        ),
        homeCatalogViewportProvider.overrideWith(
          (ref, locale) => HomeCatalogViewport(),
        ),
        homeLayoutProvider.overrideWith((ref, locale) {
          reads++;
          return cold.future;
        }),
      ],
    );
    await container.read(authControllerProvider.future);
    final updates = container.read(nativeStoreLiveUpdatesProvider);
    updates.setActive(true);
    await updates.reconcile(force: true);
    await container.pump();
    final viewport = container
        .listen(homeCatalogViewportProvider('en'), (_, _) {})
        .read();
    final home = container.listen(homeLayoutProvider('en'), (_, _) {});
    expect(home.read().hasValue, isFalse);
    viewport.setVisible(false);
    for (var i = 0; i < 5; i++) {
      stock++;
      await updates.reconcile();
      await container.pump();
    }
    expect(viewport.needsRefresh, isFalse);
    expect(reads, 1);
    viewport.setVisible(true);
    expect(viewport.needsRefresh, isTrue);
    cold.complete(
      HomeLayout(
        version: 1,
        page: 'home',
        locale: 'en',
        updatedAt: DateTime.utc(2026),
        blocks: const [],
      ),
    );
    await container.pump();
    expect(home.read().hasValue, isTrue);
    expect(viewport.needsRefresh, isTrue);
    expect(viewport.takeScrollRead(5), isFalse);
    expect(viewport.needsRefresh, isFalse);
  });

  for (final coverBeforeCompletion in [false, true]) {
    test('stock bursts during a visible first Home read coalesce '
        '(covered before completion: $coverBeforeCompletion)', () async {
      SharedPreferences.setMockInitialValues({});
      var stock = 1;
      final dio = _revisionClient(() => stock, () => 1);
      final cold = Completer<HomeLayout>();
      var reads = 0;
      HomeLayout layout(int version) => HomeLayout(
        version: version,
        page: 'home',
        locale: 'en',
        updatedAt: DateTime.utc(2026),
        blocks: const [],
      );
      final container = ProviderContainer.test(
        overrides: [
          appLocaleProvider.overrideWithValue(const Locale('en')),
          authControllerProvider.overrideWith(() => _Shopper(false)),
          nativeStoreChangeTransportProvider.overrideWithValue(
            DioStoreChangeTransport(dio: dio, storeUrl: _origin),
          ),
          homeCatalogViewportProvider.overrideWith(
            (ref, locale) => HomeCatalogViewport(),
          ),
          homeLayoutProvider.overrideWith((ref, locale) {
            reads++;
            return reads == 1 ? cold.future : Future.value(layout(2));
          }),
        ],
      );
      await container.read(authControllerProvider.future);
      final updates = container.read(nativeStoreLiveUpdatesProvider);
      updates.setActive(true);
      await updates.reconcile(force: true);
      await container.pump();
      expect(container.exists(homeLayoutProvider('en')), isFalse);
      expect(container.exists(homeCatalogViewportProvider('en')), isFalse);
      final viewport = container
          .listen(homeCatalogViewportProvider('en'), (_, _) {})
          .read();
      final home = container.listen(homeLayoutProvider('en'), (_, _) {});
      for (var i = 0; i < 5; i++) {
        stock++;
        await updates.reconcile();
        await container.pump();
      }
      expect(reads, 1);
      expect(home.read().hasValue, isFalse);
      if (coverBeforeCompletion) viewport.setVisible(false);
      final firstRead = container.read(homeLayoutProvider('en').future);
      cold.complete(layout(1));
      await firstRead;
      await container.pump();
      // Wait for Riverpod's queued invalidation to settle before reading its value.
      await container.read(homeLayoutProvider('en').future);
      await container.pump();
      expect(reads, coverBeforeCompletion ? 1 : 2);
      expect(home.read().requireValue.version, coverBeforeCompletion ? 1 : 2);
      viewport.setVisible(true);
      expect(viewport.needsRefresh, coverBeforeCompletion);
      expect(container.exists(homeLayoutProvider('ar')), isFalse);
    });
  }

  for (final signedIn in [false, true]) {
    for (final empty in [false, true]) {
      test('stock alerts for signedIn=$signedIn and empty=$empty', () async {
        SharedPreferences.setMockInitialValues({});
        var stock = 1;
        var catalog = 1;
        final dio = _revisionClient(() => stock, () => catalog);
        final cart = _Cart(empty);
        final container = ProviderContainer.test(
          overrides: [
            appLocaleProvider.overrideWithValue(const Locale('en')),
            authControllerProvider.overrideWith(() => _Shopper(signedIn)),
            cartControllerProvider.overrideWith(() => cart),
            nativeStoreChangeTransportProvider.overrideWithValue(
              DioStoreChangeTransport(dio: dio, storeUrl: _origin),
            ),
          ],
        );
        await container.read(authControllerProvider.future);
        final updates = container.read(nativeStoreLiveUpdatesProvider);
        updates.setActive(true);
        await updates.reconcile(force: true);
        await container.pump();
        expect(container.exists(cartControllerProvider), isFalse);
        await container.read(cartControllerProvider.future);
        final bus = container.read(storeCatalogChangeBusProvider);
        final first = bus.catalogRevision;
        for (var i = 0; i < 5; i++) {
          stock++;
          await updates.reconcile();
          await container.pump();
        }
        expect(bus.catalogRevision, first + 5);
        final expected = !signedIn && empty ? 0 : 5;
        expect(cart.refreshes, expected);
        catalog++;
        stock++;
        await updates.reconcile();
        await container.pump();
        expect(cart.refreshes, expected + 1);
        await updates.reconcile(force: true);
        await container.pump();
        expect(cart.refreshes, expected + 2);
      });
    }
  }
}
