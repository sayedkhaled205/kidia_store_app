import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';

class HomeLayout {
  HomeLayout({
    required this.version,
    required this.page,
    required this.locale,
    required this.updatedAt,
    required List<HomeBlock> blocks,
    this.catalogDesignIdentity,
  }) : blocks = List<HomeBlock>.unmodifiable(blocks);

  final int version;
  final String page;
  final String locale;
  final DateTime updatedAt;
  final Object? catalogDesignIdentity;

  /// نسخة غير قابلة للتعديل لحماية ترتيب الـBlocks القادم من WordPress.
  final List<HomeBlock> blocks;

  List<HomeBlock> get enabledBlocks {
    return List<HomeBlock>.unmodifiable(
      blocks.where((HomeBlock block) => block.enabled),
    );
  }

  bool get isEmpty => enabledBlocks.isEmpty;

  bool get isNotEmpty => enabledBlocks.isNotEmpty;

  Map<String, HomeBlock> get resolvedCatalogBlocks => {
    for (final block in blocks)
      if (block is ProductGridBlock ||
          block is ProductCarouselBlock ||
          block is CategoryGridBlock)
        block.id: block,
  };

  HomeLayout keepResolvedCatalogFrom(HomeLayout? previous) {
    if (previous == null ||
        !identical(previous.catalogDesignIdentity, catalogDesignIdentity) ||
        version != previous.version ||
        updatedAt != previous.updatedAt ||
        page != previous.page ||
        locale != previous.locale) {
      return this;
    }
    final resolved = previous.resolvedCatalogBlocks;
    return HomeLayout(
      version: version,
      page: page,
      locale: locale,
      updatedAt: updatedAt,
      catalogDesignIdentity: catalogDesignIdentity,
      blocks: [
        for (final block in blocks)
          if (block is CatalogLoadingBlock || block is CatalogUnavailableBlock)
            resolved[block.id] ?? block
          else
            block,
      ],
    );
  }
}
