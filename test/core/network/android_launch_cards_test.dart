import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/core/network/launch_cover_service.dart';
import 'package:mobishop_store_app/core/network/store_api_client.dart';
import 'package:mobishop_store_app/features/catalog/data/datasources/catalog_remote_data_source.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';

const _origin = 'https://fashion.example';
const _path = '/wp-json/wc/store/v1/products';
const _channel = MethodChannel('app.woomobile/home_cards');
const _query = {
  'page': '1',
  'per_page': '12',
  'orderby': 'date',
  'order': 'desc',
  '_fields':
      'id,name,prices,images,is_in_stock,average_rating,review_count,brands,extensions',
};

Map<String, Object> _nativeResult() => {
  'uri': Uri.parse(
    '$_origin$_path',
  ).replace(queryParameters: _query).toString(),
  'body': utf8.encode(
    jsonEncode([
      {
        'id': 421,
        'name': 'قميص',
        'images': [],
        'is_in_stock': true,
        'prices': {'price': '25000', 'currency_code': 'EGP'},
      },
    ]),
  ),
  'total': '14',
  'pages': '2',
};

Map<String, Object> _nativeProduct({Object id = 421}) => {
  'uri': '$_origin$_path/421',
  'body': utf8.encode(
    jsonEncode({
      'id': id,
      'name': 'Shirt',
      'images': [],
      'is_in_stock': false,
      'prices': {'price': '25000', 'currency_code': 'USD'},
    }),
  ),
};

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late List<RequestOptions> network;
  late Future<Object?> Function() respond;

  DioStoreApiClient client([String origin = _origin]) {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          network.add(options);
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              data: <dynamic>[],
              statusCode: 200,
            ),
          );
        },
      ),
    );
    return DioStoreApiClient(storeUri: Uri.parse(origin), dio: dio);
  }

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    LaunchCoverService.install(_origin);
    calls = [];
    network = [];
    respond = () async => _nativeResult();
    messenger.setMockMethodCallHandler(_channel, (call) {
      calls.add(call);
      return respond();
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(_channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  final android =
      !kIsWeb &&
      !AppConfig.isCmsPreview &&
      AppConfig.commercePlatform == CommercePlatform.wooCommerce;

  test('only canonical HTTPS merchant roots are eligible', () {
    expect(nativeHomeOrigin('https://FaShIoN.example:443/'), _origin);
    for (final value in [
      'https://fashion.example/@other',
      'https://fashion.example/shop/..',
      'https://fashion.example:8443',
      'https://localhost',
      'https://dev.local',
      'https://127.0.0.1',
      'https://[::1]',
      'https://store..example',
      'https://@fashion.example',
      'https://other@fashion.example',
      'https://fashion.example?query',
      'https://fashion.example#anchor',
      'http://fashion.example',
    ]) {
      expect(nativeHomeOrigin(value), isNull, reason: value);
    }
  });

  test(
    'a product read joins only once and leaves the Home channel separate',
    () async {
      final api = client();
      final source = StoreApiCatalogRemoteDataSource(api);
      respond = () async => _nativeProduct();
      final product = await source.fetchProduct(421);
      expect(product.id, 421);
      expect(product.name, 'Shirt');
      expect(calls.single.method, 'takeProduct');
      expect(calls.single.arguments, '421');
      expect(network, isEmpty);

      await api.get('$_path/421');
      expect(network, hasLength(1));
      expect(calls, hasLength(1));
      respond = () async => _nativeResult();
      await api.get(_path, queryParameters: _query);
      expect(calls.last.method, 'take');
      expect(network, hasLength(1));
    },
    skip: !android,
  );

  test(
    'product joins exclude other stores, variants, filters and refreshes',
    () async {
      for (final origin in [
        '$_origin/store',
        '$_origin:8443',
        'https://other.example',
      ]) {
        await client(origin).get('$_path/421');
      }
      for (final id in [
        '0',
        '0421',
        '-1',
        '9223372036854775808',
        '421/',
        '421/variations',
      ]) {
        await client().get('$_path/$id');
      }
      for (final params in [
        {'_fields': 'id'},
        {'_mobile_cache_bust': '1'},
        {'_mobile_cache_bust': null},
      ]) {
        await client().get('$_path/421', queryParameters: params);
      }
      expect(calls, isEmpty);
      expect(network, hasLength(12));
    },
  );

  test(
    'mismatched product IDs, origins, malformed data and native errors retry via Dio',
    () async {
      final cases = <Future<Object?> Function()>[
        () async => null,
        () async => throw PlatformException(code: 'unavailable'),
        () async =>
            _nativeProduct()..['uri'] = 'https://other.example$_path/421',
        () async => _nativeProduct()..['uri'] = '$_origin$_path/422',
        () async => _nativeProduct()..['uri'] = '$_origin$_path/421?other=1',
        () async => _nativeProduct(id: 422),
        () async => _nativeProduct(id: 421.0),
        () async => _nativeProduct()..['body'] = Uint8List(512 * 1024 + 1),
        () async => _nativeProduct()..['body'] = utf8.encode('{"id":421}'),
        () async => _nativeProduct()..['body'] = utf8.encode('invalid'),
      ];
      for (final action in cases) {
        respond = action;
        final response = await client().get('$_path/421');
        expect(response.data, isEmpty);
      }
      expect(calls, hasLength(cases.length));
      expect(network, hasLength(cases.length));
    },
    skip: !android,
  );

  test('exact catalog page size is supplied to Android', () async {
    final query = {..._query, 'per_page': '8'};
    final uri = Uri.parse('$_origin$_path').replace(queryParameters: query);
    respond = () async => _nativeResult()..['uri'] = uri.toString();
    final result = await client().get(_path, queryParameters: query);
    expect(result.data.single['id'], 421);
    expect(calls.single.arguments, 8);
    expect(network, isEmpty);
    // A live design change must never consume another page size.
    await client().get(_path, queryParameters: _query);
    expect(network, hasLength(1));
  }, skip: !android);

  test(
    'first Home request shares one native read and keeps Woo pagination',
    () async {
      final api = client();
      final source = StoreApiCatalogRemoteDataSource(api);
      final page = await source.fetchProducts(
        CatalogProductQuery(perPage: 12, homeCardsOnly: true),
      );
      expect(page.items.single.name, 'قميص');
      expect(page.totalItems, 14);
      expect(page.totalPages, 2);
      expect(calls.single.method, 'take');
      expect(calls.single.arguments, 12);
      expect(network, isEmpty);
      await api.get(_path, queryParameters: _query);
      expect(network, hasLength(1));
      expect(calls, hasLength(1));
    },
    skip: !android,
  );

  test(
    'other stores, filters, duplicate values and refreshes use Dio',
    () async {
      for (final origin in [
        '$_origin/store',
        '$_origin:8443',
        'https://other.invalid',
      ]) {
        await client(origin).get(_path, queryParameters: _query);
      }
      final api = client();
      await api.get('$_path/421', queryParameters: _query);
      for (final extra in [
        {'page': 2},
        {'per_page': 25},
        {'_fields': 'id'},
        {'_mobile_cache_bust': 101},
        {'_mobile_cache_bust': null},
        {'search': 'shirt'},
        {
          'order': ['desc', 'desc'],
        },
      ]) {
        await api.get(_path, queryParameters: {..._query, ...extra});
      }
      expect(network, hasLength(11));
      expect(calls, isEmpty);
    },
  );

  test('iOS and preview stay on the normal transport', () async {
    if (android) debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await client().get(_path, queryParameters: _query);
    await client().get('$_path/421');
    expect(network, hasLength(2));
    expect(calls, isEmpty);
  });

  test(
    'missing, mismatched, oversized, invalid and late results fall back',
    () async {
      final cases = <Future<Object?> Function()>[
        () async => null,
        () async => throw PlatformException(code: 'offline'),
        () async => _nativeResult()..['uri'] = 'https://elsewhere.invalid/',
        () async => _nativeResult()
          ..['uri'] = Uri.parse(
            'https://other.example$_path',
          ).replace(queryParameters: _query).toString(),
        () async => _nativeResult()..['uri'] = '$_origin$_path?page=2',
        () async => _nativeResult()..['body'] = Uint8List(512 * 1024 + 1),
        () async => _nativeResult()..['body'] = utf8.encode('[{}]'),
        () async => _nativeResult()..['body'] = utf8.encode('bad json'),
        () async => _nativeResult()..['pages'] = 'not a number',
        () => Completer<Object?>().future,
      ];
      for (final action in cases) {
        respond = action;
        final response = await client().get(_path, queryParameters: _query);
        expect(response.data, isEmpty);
      }
      expect(calls, hasLength(cases.length));
      expect(network, hasLength(cases.length));
    },
    skip: !android,
  );
}
