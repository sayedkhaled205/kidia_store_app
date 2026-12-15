import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_design_bundle58.dart';
import 'package:mobishop_store_app/core/app_design/app_design_providers58.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/features/home/presentation/pages/home_page.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';

import 'app_design_fixture58.dart';

class _Catalog implements CatalogRepository {
  final products = Completer<CatalogPage<CatalogProduct>>();

  @override
  Future<CatalogPage<CatalogProduct>> getProducts(CatalogProductQuery query) =>
      products.future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'first frame uses approved content with the catalog still pending',
    (tester) async {
      final fixture = appDesignFixture58()..['platform'] = 'woocommerce';
      final home = appDesignMap58(fixture['home']);
      home['blocks'] = (home['blocks'] as List).take(2).toList();
      final design = AppDesignBundle58.fromEncoded(
        appDesignRawEncoded58(fixture),
        platform: CommercePlatform.wooCommerce,
        storeOrigin: Uri.parse(appDesignOrigin58),
      );
      final catalog = _Catalog();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            portableAppDesign58Provider.overrideWithValue(design),
            catalogRepositoryProvider.overrideWithValue(catalog),
            cmsPageLayoutProvider.overrideWith(
              (ref, page) => CmsPageLayout.fallback(page),
            ),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            supportedLocales: [Locale('en')],
            home: HomePage(),
          ),
        ),
      );
      expect(catalog.products.isCompleted, isFalse);
      expect(find.text('Saved heading'), findsOneWidget);
      expect(tester.takeException(), isNull);
      catalog.products.complete(
        const CatalogPage(
          items: [],
          page: 1,
          perPage: 8,
          totalItems: 0,
          totalPages: 0,
        ),
      );
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
