import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/shared/widgets/product/shared_product_card_provider.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card_data.dart';

class CatalogProductCard extends ConsumerWidget {
  const CatalogProductCard({
    required this.product,
    required this.onTap,
    this.settings,
    this.sharedStyleOverrides = const <String, dynamic>{},
    this.fitImageRatio = false,
    this.wishlistAction,
    super.key,
  });
  final CatalogProduct product;
  final VoidCallback? onTap;
  final CmsPageComponent? settings;
  final Map<String, dynamic> sharedStyleOverrides;
  final bool fitImageRatio;
  final Widget? wishlistAction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shared = ref.watch(sharedProductCardProvider);
    final effectiveSettings = shared == null || sharedStyleOverrides.isEmpty
        ? shared ?? settings
        : CmsPageComponent(
            id: shared.id,
            type: shared.type,
            enabled: shared.enabled,
            settings: <String, dynamic>{
              ...shared.settings,
              ...sharedStyleOverrides,
            },
          );
    return StoreProductCard(
      product: StoreProductCardData.catalog(
        product,
        shared: shared != null,
        preferCompactCover: true,
      ),
      onTap: onTap,
      settings: effectiveSettings,
      fitImageRatio: fitImageRatio,
      singleLineName: true,
      wishlistAction: wishlistAction,
    );
  }
}
