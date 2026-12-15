import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/app_design/app_design_bundle58.dart';
import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_money.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_page.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';

import 'app_design_fixture58.dart';

class _Catalog implements CatalogRepository {
  int reads = 0;

  @override
  Future<CatalogPage<CatalogProduct>> getProducts(
    CatalogProductQuery query,
  ) async {
    final id = ++reads;
    return CatalogPage(
      items: [
        CatalogProduct(
          id: id,
          name: 'Product $id',
          slug: 'product-$id',
          type: 'simple',
          prices: const CatalogMoney(
            currencyCode: 'EGP',
            currencyMinorUnit: 2,
            priceMinor: '10000',
          ),
          images: [
            CatalogImage(
              source: Uri.parse('$appDesignOrigin58/full.png'),
              compactVariant: Uri.parse('$appDesignOrigin58/compact.png'),
            ),
            CatalogImage(source: Uri.parse('$appDesignOrigin58/other.png')),
          ],
        ),
      ],
      page: 1,
      perPage: query.perPage,
      totalItems: 1,
      totalPages: 1,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AppDesignBundle58 _bundle() {
  final fixture = appDesignFixture58();
  final heading = appDesignBlock58(fixture, 'saved-heading');
  appDesignMap58(heading['data'])['title_en'] = 'English heading';
  appDesignMap58(fixture['home'])['blocks'] = [
    heading,
    {
      'id': 'promo',
      'type': 'promo_strip',
      'enabled': true,
      'data': {
        'text': 'Hello',
        'messages': ['One', 'Two'],
      },
    },
    appDesignBlock58(fixture, 'saved-products'),
  ];
  return AppDesignBundle58.fromEncoded(
    appDesignRawEncoded58(fixture),
    platform: CommercePlatform.odoo,
    storeOrigin: Uri.parse(appDesignOrigin58),
  );
}

void main() {
  test('only immutable sections are reused per design and locale', () async {
    final design = _bundle();
    final repo = _Catalog();
    final first = await design.hydrateHome(repo, locale: 'ar');
    final second = await design.hydrateHome(repo, locale: 'ar');
    expect(first.blocks.first, same(second.blocks.first));
    final promo = first.blocks.whereType<PromoStripBlock>().single;
    expect(() => promo.messages[0] = 'Changed', throwsUnsupportedError);
    expect(
      first.blocks.whereType<ProductGridBlock>().single.items.single.id,
      1,
    );
    expect(
      second.blocks.whereType<ProductGridBlock>().single.items.single.id,
      2,
    );
    final english = await design.hydrateHome(repo, locale: 'en');
    expect((english.blocks.first as TextBlock).title, 'English heading');
    expect((first.blocks.first as TextBlock).title, 'Saved heading');
    final replaced = await _bundle().hydrateHome(repo, locale: 'ar');
    expect(replaced.blocks.first, isNot(same(first.blocks.first)));
    await expectLater(
      design.hydrateHome(repo, locale: 'fr'),
      throwsFormatException,
    );
    expect(repo.reads, 4);
  });

  test('compact first image for swipe cards does not cache products', () async {
    final design = _bundle();
    final repo = _Catalog();
    expect(await design.firstHomeCovers(repo, (_) {}), [
      '$appDesignOrigin58/compact.png',
    ]);
    final idle = await design.hydrateHome(
      repo,
      locale: 'ar',
      hasCatalogDemand: (_) => false,
    );
    final template =
        idle.blocks.whereType<CatalogLoadingBlock>().single.original
            as ProductGridBlock;
    expect(template.imageSwipeEnabled, isTrue);
    expect(template.items, isEmpty);
    expect(() => template.productIds.add(1), throwsUnsupportedError);
    expect(repo.reads, 1);
    final visible = await design.hydrateHome(repo, locale: 'ar');
    expect(
      visible.blocks.whereType<ProductGridBlock>().single.items.single.id,
      2,
    );
  });
}
