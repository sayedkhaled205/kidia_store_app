@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/network/store_api_client.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';

void main() {
  Dio catalog(TargetPlatform platform) {
    final previous = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = platform;
    addTearDown(() => debugDefaultTargetPlatformOverride = previous);
    final scope = ProviderContainer();
    addTearDown(scope.dispose);
    return scope.read(catalogDioProvider);
  }

  test('only Android changes the catalog socket idle timeout', () {
    final ios = catalog(TargetPlatform.iOS);
    expect(
      (ios.httpClientAdapter as IOHttpClientAdapter).createHttpClient,
      isNull,
    );
    final android = catalog(TargetPlatform.android);
    expect(android.options.connectTimeout, const Duration(seconds: 15));
    expect(android.options.sendTimeout, const Duration(seconds: 15));
    expect(android.options.receiveTimeout, const Duration(seconds: 25));
    final adapter = android.httpClientAdapter as IOHttpClientAdapter;
    final client = adapter.createHttpClient!();
    addTearDown(client.close);
    expect(client.idleTimeout, const Duration(seconds: 20));
  });

  test(
    'four seconds apart, two Android reads reuse a socket and get fresh stock and price',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final ports = <int>[];
      var changed = false;
      server.listen((request) async {
        ports.add(request.connectionInfo!.remotePort);
        expect(request.method, 'GET');
        expect(request.uri.path, '/wp-json/wc/store/v1/products');
        expect(request.headers.value('cache-control'), contains('no-store'));
        await request.drain<void>();
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode([
            {
              'id': 42,
              'prices': {'price': changed ? '7500' : '9000'},
              'is_in_stock': !changed,
            },
          ]),
        );
        await request.response.close();
      });

      final origin = Uri.parse('http://127.0.0.1:${server.port}');
      final standard = Dio();
      addTearDown(standard.close);
      final clients = [
        DioStoreApiClient(storeUri: origin, dio: standard),
        DioStoreApiClient(
          storeUri: origin,
          dio: catalog(TargetPlatform.android),
        ),
      ];
      Future<void> readBoth() async {
        for (final client in clients) {
          final response = await client.get(
            '/wp-json/wc/store/v1/products',
            queryParameters: const {'on_sale': true},
          );
          final product = (response.data as List).single;
          expect(product['prices']['price'], changed ? '7500' : '9000');
          expect(product['is_in_stock'], !changed);
        }
      }

      await HttpOverrides.runWithHttpOverrides(() async {
        await readBoth();
        await Future<void>.delayed(const Duration(seconds: 4));
        expect(ports, hasLength(2));
        changed = true;
        await readBoth();
        expect(ports, hasLength(4));
        expect(
          ports[2],
          isNot(ports[0]),
          reason: 'default Dio expires after 3s',
        );
        expect(
          ports[3],
          ports[1],
          reason: 'the Android connection is still open',
        );
      }, _LoopbackOnly());
    },
  );
}

class _LoopbackOnly extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..findProxy = (uri) {
        if (uri.host != '127.0.0.1') throw StateError('Expected loopback');
        return 'DIRECT';
      };
  }
}
