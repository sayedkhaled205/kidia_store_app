import 'package:flutter/material.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_product_loading_placeholder.dart';

abstract final class HomeBlockFactory {
  const HomeBlockFactory._();

  static Widget create({
    required HomeBlock block,
    required ValueChanged<HomeAction> onAction,
  }) {
    if (block is CatalogLoadingBlock) {
      final original = block.original;
      if (original is ProductGridBlock || original is ProductCarouselBlock) {
        return HomeProductLoadingPlaceholder(block: original);
      }
      final title = switch (original) {
        CategoryGridBlock value => value.title,
        _ => null,
      };
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title?.isNotEmpty == true) Text(title!),
            const SizedBox(height: 12),
            const SizedBox(
              height: 104,
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
        ),
      );
    }
    if (block is CatalogUnavailableBlock) {
      return Builder(
        builder: (context) {
          final arabic = Localizations.localeOf(context).languageCode == 'ar';
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Center(
              child: TextButton.icon(
                onPressed: () =>
                    onAction(const HomeAction(type: 'retry_home', value: '')),
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(
                  arabic ? 'إعادة تحميل هذا القسم' : 'Reload this section',
                ),
              ),
            ),
          );
        },
      );
    }
    return switch (block) {
      AppHeaderBlock appHeaderBlock => AppHeaderBlockWidget(
        block: appHeaderBlock,
        onAction: onAction,
      ),
      HeroSliderBlock heroSliderBlock => HeroSliderBlockWidget(
        block: heroSliderBlock,
        onAction: onAction,
      ),
      CategoryGridBlock categoryGridBlock => CategoryGridBlockWidget(
        block: categoryGridBlock,
        onAction: onAction,
      ),
      ImageBannerBlock imageBannerBlock => ImageBannerBlockWidget(
        block: imageBannerBlock,
        onAction: onAction,
      ),
      ProductCarouselBlock productCarouselBlock => ProductCarouselBlockWidget(
        block: productCarouselBlock,
        onAction: onAction,
      ),
      ProductGridBlock productGridBlock => ProductGridBlockWidget(
        block: productGridBlock,
        onAction: onAction,
      ),
      BundleCollectionBlock bundleCollectionBlock =>
        BundleCollectionBlockWidget(
          block: bundleCollectionBlock,
          onAction: onAction,
        ),
      SectionHeaderBlock sectionHeaderBlock => SectionHeaderBlockWidget(
        block: sectionHeaderBlock,
        onAction: onAction,
      ),
      BrandCarouselBlock brandCarouselBlock => BrandCarouselBlockWidget(
        block: brandCarouselBlock,
        onAction: onAction,
      ),
      PromoStripBlock promoStripBlock => PromoStripBlockWidget(
        block: promoStripBlock,
        onAction: onAction,
      ),
      CouponBannerBlock couponBannerBlock => CouponBannerBlockWidget(
        block: couponBannerBlock,
        onAction: onAction,
      ),
      CountdownBlock countdownBlock => CountdownBlockWidget(
        block: countdownBlock,
        onAction: onAction,
      ),
      VideoBannerBlock videoBannerBlock => VideoBannerBlockWidget(
        block: videoBannerBlock,
        onAction: onAction,
      ),
      TextBlock textBlock => TextBlockWidget(block: textBlock),
      DividerBlock dividerBlock => DividerBlockWidget(block: dividerBlock),
      SpacerBlock spacerBlock => SizedBox(height: spacerBlock.height),
      QuickLinksBlock quickLinksBlock => QuickLinksBlockWidget(
        block: quickLinksBlock,
        onAction: onAction,
      ),
      BannerGridBlock bannerGridBlock => BannerGridBlockWidget(
        block: bannerGridBlock,
        onAction: onAction,
      ),
      _ => const SizedBox.shrink(),
    };
  }
}
