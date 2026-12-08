import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/analytics/mobile_analytics.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/features/cart/data/models/cart_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/cart/data/cart_test_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('first-party analytics isolation', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test(
      'real303 never sends the fixture credential to another origin',
      () async {
        final overrides = HttpOverrides.current;
        HttpOverrides.global = null;
        final merchant = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final foreign = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        var foreignRequests = 0;
        var merchantRequests = 0;
        merchant.listen((request) async {
          merchantRequests++;
          await request.drain<void>();
          request.response.statusCode = HttpStatus.seeOther;
          request.response.headers.set(
            HttpHeaders.locationHeader,
            'http://127.0.0.1:${foreign.port}/target',
          );
          await request.response.close();
        });
        foreign.listen((request) async {
          foreignRequests++;
          await request.drain<void>();
          request.response.statusCode = 200;
          await request.response.close();
        });
        final dio = Dio();
        dio.httpClientAdapter = IOHttpClientAdapter(
          createHttpClient: () => HttpClient()..findProxy = (_) => 'DIRECT',
        );
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              // Route this fixture into two local servers; never contact the store.
              request.path =
                  'http://127.0.0.1:${merchant.port}/analytics/event';
              handler.next(request);
            },
          ),
        );
        try {
          await MobileAnalytics(
            dio: dio,
          ).track('login', authToken: 'fixture-session-A');
          expect(merchantRequests, 1);
          expect(foreignRequests, 0);
        } finally {
          dio.close(force: true);
          await merchant.close(force: true);
          await foreign.close(force: true);
          HttpOverrides.global = overrides;
        }
      },
    );

    test('event POST disables redirects and keeps a 303 unresolved', () async {
      final h = await _Harness.create()
        ..status = 303;
      await h.analytics.track('login', authToken: 'fixture-session-A');
      expect(h.requests.single.followRedirects, isFalse);
      expect(h.requests.single.maxRedirects, 0);
      expect(h.pending, hasLength(1));
    });

    test('cart POST disables redirects without persisting its token', () async {
      final h = await _Harness.create();
      final cart = CartModel.fromJson(cartJsonFixture()).toEntity();
      await h.analytics.captureCart(cart, authToken: 'fixture-session-A');
      expect(h.requests.single.uri.path, endsWith('/analytics/cart'));
      expect(h.requests.single.followRedirects, isFalse);
      expect(h.requests.single.maxRedirects, 0);
      expect(
        h.requests.single.headers['X-MobiShop-Session'],
        'fixture-session-A',
      );
      expect(h.storedText, isNot(contains('fixture-session-A')));
    });

    test(
      'account A offline event is never sent with account B credential',
      () async {
        final h = await _Harness.create()
          ..offline = true;
        await h.analytics.track(
          'login',
          label: 'A',
          authToken: 'fixture-session-A',
        );
        expect(h.pending, hasLength(1));
        h.offline = false;
        h.requests.clear();
        await h.analytics.track(
          'login',
          label: 'B',
          authToken: 'fixture-session-B',
        );
        expect(h.requests, hasLength(1));
        expect(h.requests.single.data['label'], 'B');
        expect(
          h.requests.single.headers['X-MobiShop-Session'],
          'fixture-session-B',
        );
        expect(h.pending, isEmpty);
      },
    );

    test('guest backlog stays anonymous when login flushes it', () async {
      final h = await _Harness.create()
        ..offline = true;
      await h.analytics.track('view_item', objectId: 42);
      h.offline = false;
      h.requests.clear();
      await h.analytics.track('login', authToken: 'fixture-session-B');
      expect(h.requests, hasLength(2));
      expect(h.requests.first.data['event'], 'view_item');
      expect(h.requests.first.headers['X-MobiShop-Session'], isNull);
      expect(
        h.requests.last.headers['X-MobiShop-Session'],
        'fixture-session-B',
      );
      expect(h.pending, isEmpty);
    });

    test(
      'same session retries its own records without storing raw credentials',
      () async {
        final h = await _Harness.create()
          ..offline = true;
        await h.analytics.track(
          'purchase',
          orderId: 123,
          value: 42,
          currency: 'EGP',
          authToken: 'fixture-session-A',
        );
        expect(h.pending, hasLength(1));
        expect(h.storedText, isNot(contains('fixture-session-A')));
        final freshInstance = MobileAnalytics(
          dio: h.dio,
          preferences: Future.value(h.preferences),
        );
        h.offline = false;
        h.requests.clear();
        await freshInstance.track('login', authToken: 'fixture-session-A');
        expect(h.requests, hasLength(2));
        expect(h.requests.first.data['event_id'], 'mobile-purchase-123');
        expect(h.requests.first.data['value'], 42);
        expect(h.requests.first.data['currency'], 'EGP');
        for (final request in h.requests) {
          expect(request.headers['X-MobiShop-Session'], 'fixture-session-A');
          expect((request.data as Map).keys, isNot(contains('owner')));
          expect((request.data as Map).keys, isNot(contains('payload')));
        }
        expect(h.pending, isEmpty);
      },
    );

    test('ownerless legacy backlog is discarded on upgrade', () async {
      SharedPreferences.setMockInitialValues({
        'mobishop_mobile_analytics_client_v1': 'fixture-existing-client',
        'unrelated_shop_setting': 'unchanged',
        'mobishop_mobile_analytics_queue_v1': [
          jsonEncode({
            'event_id': 'legacy-event',
            'event': 'login',
            'label': 'unknown-owner',
            'client_id': 'fixture-client',
            'session_id': 'fixture-process',
          }),
        ],
      });
      final h = await _Harness.create();
      await h.analytics.track(
        'login',
        label: 'new-owner',
        authToken: 'fixture-session-B',
      );
      expect(h.requests, hasLength(1));
      expect(h.requests.single.data['label'], 'new-owner');
      expect(h.requests.single.data['client_id'], 'fixture-existing-client');
      expect(h.preferences.getString('unrelated_shop_setting'), 'unchanged');
      expect(
        h.preferences.containsKey('mobishop_mobile_analytics_queue_v1'),
        isFalse,
      );
    });

    test(
      'a foreign-origin 200 cannot acknowledge or remove queued events',
      () async {
        final h = await _Harness.create()
          ..foreignResponse = true;
        await h.analytics.track('login', authToken: 'fixture-session-A');
        expect(h.pending, hasLength(1));
        h.foreignResponse = false;
        h.requests.clear();
        await h.analytics.track('login', authToken: 'fixture-session-A');
        expect(h.requests, hasLength(2));
        expect(h.pending, isEmpty);
      },
    );

    test(
      'anonymous activity cannot reattribute an authenticated backlog',
      () async {
        final h = await _Harness.create()
          ..offline = true;
        await h.analytics.track(
          'login',
          label: 'A',
          authToken: 'fixture-session-A',
        );
        h.offline = false;
        h.requests.clear();
        await h.analytics.track('app_resume');
        expect(h.requests, hasLength(1));
        expect(h.requests.single.data['event'], 'app_resume');
        expect(h.requests.single.headers['X-MobiShop-Session'], isNull);
        expect(h.pending, hasLength(1));
        h.requests.clear();
        await h.analytics.track('login', authToken: 'fixture-session-A');
        expect(h.requests, hasLength(2));
        expect(h.requests.first.data['label'], 'A');
        expect(
          h.requests.first.headers['X-MobiShop-Session'],
          'fixture-session-A',
        );
        expect(h.pending, isEmpty);
      },
    );
  }, skip: !AppConfig.hasConfiguredStore);
}

class _Harness {
  _Harness(this.preferences) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          if (offline) {
            handler.reject(
              DioException(
                requestOptions: request,
                type: DioExceptionType.connectionError,
                error: 'fixture offline',
              ),
            );
            return;
          }
          handler.resolve(
            Response<void>(
              requestOptions: foreignResponse
                  ? RequestOptions(path: 'https://foreign.example.invalid/ack')
                  : request,
              statusCode: status,
            ),
          );
        },
      ),
    );
    analytics = MobileAnalytics(
      dio: dio,
      preferences: Future.value(preferences),
    );
  }
  static Future<_Harness> create() async =>
      _Harness(await SharedPreferences.getInstance());
  final SharedPreferences preferences;
  final dio = Dio();
  final requests = <RequestOptions>[];
  late final MobileAnalytics analytics;
  bool offline = false;
  bool foreignResponse = false;
  int status = 200;
  List<String> get pending => preferences
      .getKeys()
      .where((key) => key.startsWith('mobishop_mobile_analytics_queue_'))
      .expand((key) => preferences.getStringList(key) ?? const <String>[])
      .toList();
  String get storedText =>
      preferences.getKeys().map((key) => '${preferences.get(key)}').join('\n');
}
