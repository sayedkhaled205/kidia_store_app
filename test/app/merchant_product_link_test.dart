import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/app/app_router.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';

void main() {
  testWidgets(
    'Android links resolve strictly and leave the login callback untouched',
    (tester) async {
      const store = 'https://shop.example';
      String? savedOrigin = store;
      var reads = 0;
      final router = createAppRouter(
        productLinkOrigin: () {
          reads++;
          return savedOrigin;
        },
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      final context = tester.element(find.byType(ScaffoldMessenger));

      Future<String> resolve(String url) async {
        final match = await router.routeInformationParser
            .parseRouteInformationWithDependencies(
              RouteInformation(uri: Uri.parse(url)),
              context,
            );
        expect(match.isError, isFalse);
        return match.uri.toString();
      }

      const login = 'mobishop-store-app://auth/social-callback?code=a&state=b';
      expect(await resolve(login), login);
      expect(await resolve('/product/11'), '/product/11');
      expect(reads, 0);
      expect(
        await resolve('$store/app/product/17?utm_source=share#x'),
        '/product/17',
      );
      expect(await resolve('$store/app/product/23/'), '/product/23');
      for (final link in [
        'https://other.example/app/product/17',
        'https://other.example/product/17',
        'https://shop.example/checkout',
        'http://shop.example/app/product/17',
        'mobishop-store-app://other/social-callback?code=a&state=b',
        '$store/app/product/-17',
        '$store/app/product/0017',
      ]) {
        expect(await resolve(link), '/', reason: link);
      }
      savedOrigin = null;
      expect(await resolve('$store/app/product/17'), '/');
      expect(await resolve(login), login);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    skip:
        kIsWeb ||
        AppConfig.isCmsPreview ||
        AppConfig.commercePlatform != CommercePlatform.wooCommerce,
  );
}
