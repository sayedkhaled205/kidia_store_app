import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/app/app_startup_provider.dart';
import 'package:mobishop_store_app/core/app_design/app_design_bundle58.dart';
import 'package:mobishop_store_app/core/app_design/app_design_providers58.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/splash/presentation/splash_providers.dart';
import 'package:mobishop_store_app/features/home/presentation/providers/home_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/app_design/app_design_fixture58.dart';

const _origin = 'https://store.example';

class _PendingCatalog extends Fake implements CatalogRepository {
  int requests = 0;

  @override
  Future<CatalogPage<CatalogProduct>> getProducts(CatalogProductQuery query) {
    requests++;
    return Completer<CatalogPage<CatalogProduct>>().future;
  }
}

AppDesignBundle58 _design({
  String origin = _origin,
  int durationMs = 1300,
  bool wishlistEnabled = true,
  bool customLogo = false,
}) {
  final data = appDesignFixture58()
    ..['platform'] = 'woocommerce'
    ..['store_origin'] = origin;
  appDesignMap58(
    data['identity'],
  ).addAll({'app_name': 'Merchant', 'logo_url': '$origin/logo.webp'});
  appDesignMap58(data['splash']).addAll({
    'image_url': customLogo ? '$origin/seasonal.webp' : '$origin/logo.webp',
    'background_color': '#FFFFFF',
    'background_color_end': '#FFFFFF',
    'duration_ms': durationMs,
    'image_width': 264,
    'image_height': 108,
    'image_shape': 'none',
    'show_store_name': false,
    'store_name': 'Merchant',
    'text_color': '#253A46',
    'show_loader': true,
    'loader_color': '#4EA999',
  });
  data['pages']['wishlist']['enabled'] = wishlistEnabled;
  appDesignMap58(data['home'])['blocks'] = [
    appDesignBlock58(data, 'saved-products'),
  ];
  return AppDesignBundle58.fromEncoded(
    appDesignRawEncoded58(data),
    platform: CommercePlatform.wooCommerce,
    storeOrigin: Uri.parse(origin),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'Native saved navigation is ready on first read and follows publication',
    (tester) async {
      final design = _design(wishlistEnabled: false);
      final container = ProviderContainer(
        overrides: [portableAppDesign58Provider.overrideWithValue(design)],
      );
      addTearDown(container.dispose);
      for (final page in ['home', 'category', 'wishlist', 'account']) {
        final layout = container.read(cmsPageLayoutProvider(page));
        expect(layout.isLoading, isFalse, reason: page);
        expect(layout.requireValue.enabled, page != 'wishlist');
        expect(layout.requireValue.settings, design.pageLayout(page).settings);
      }
      container.updateOverrides([
        portableAppDesign58Provider.overrideWithValue(_design()),
      ]);
      await tester.pump(Duration.zero);
      final wishlist = cmsPageLayoutProvider('wishlist');
      expect(container.read(wishlist).requireValue.enabled, isTrue);
      expect((await container.read(wishlist.future)).enabled, isTrue);
      expect(container.exists(cmsPageLayoutRemoteDataSourceProvider), isFalse);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
    skip: kIsWeb || AppConfig.isCmsPreview,
  );

  testWidgets(
    'A matching Woo merchant opens during first catalog read without a second logo hold',
    (tester) async {
      final catalog = _PendingCatalog();
      final container = ProviderContainer(
        overrides: [
          homeStoreUrlProvider.overrideWithValue('$_origin/'),
          portableAppDesign58Provider.overrideWithValue(_design()),
          catalogRepositoryProvider.overrideWithValue(catalog),
        ],
      );
      addTearDown(container.dispose);
      container.read(appStartupProvider);
      await tester.pump();
      expect(catalog.requests, 1);
      expect(container.read(appStartupProvider).hasValue, isTrue);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  for (final (origin, durationMs, customLogo) in [
    (_origin, 1650, false),
    (_origin, 1300, true),
    ('$_origin/another', 1300, false),
    ('https://other.invalid', 1300, false),
  ]) {
    testWidgets('Honor configured ${durationMs}ms at $origin', (tester) async {
      final catalog = _PendingCatalog();
      final container = ProviderContainer(
        overrides: [
          homeStoreUrlProvider.overrideWithValue(_origin),
          portableAppDesign58Provider.overrideWithValue(
            _design(
              origin: origin,
              durationMs: durationMs,
              customLogo: customLogo,
            ),
          ),
          catalogRepositoryProvider.overrideWithValue(catalog),
        ],
      );
      addTearDown(container.dispose);
      container.read(appStartupProvider);
      await tester.pump();
      expect(catalog.requests, origin == _origin ? 1 : 0);
      await tester.pump(Duration(milliseconds: durationMs - 1));
      expect(container.read(appStartupProvider).isLoading, isTrue);
      await tester.pump(const Duration(milliseconds: 1));
      expect(container.read(appStartupProvider).hasValue, isTrue);
    });
  }

  testWidgets('Startup still blocks on failed branding until retry succeeds', (
    tester,
  ) async {
    final design = _design();
    int attempts = 0;
    final container = ProviderContainer(
      overrides: [
        homeStoreUrlProvider.overrideWithValue(_origin),
        portableAppDesign58Provider.overrideWithValue(design),
        catalogRepositoryProvider.overrideWithValue(_PendingCatalog()),
        splashConfigProvider.overrideWith((_) async {
          if (attempts++ == 0) throw StateError('Unavailable');
          return design.splash;
        }),
      ],
      retry: (_, _) => null,
    );
    addTearDown(container.dispose);
    container.read(appStartupProvider);
    await tester.pump();
    expect(
      container.read(appStartupProvider).error,
      isA<AppStartupBrandingException>(),
    );
    container.invalidate(appStartupProvider);
    container.read(appStartupProvider);
    await tester.pump(Duration.zero);
    expect(container.read(appStartupProvider).hasValue, isTrue);
    expect(attempts, 2);
  });
}
