import 'package:mobishop_store_app/features/page_builder/presentation/widgets/preview_edit_region.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_factory.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_frame.dart';
import 'kids_home_product_feed.dart';

class HomeBlockRenderer extends StatelessWidget {
  const HomeBlockRenderer({
    required this.blocks,
    required this.onAction,
    this.keyForBlock,
    this.scrollController,
    this.onCatalogDemand,
    super.key,
  });

  final List<HomeBlock> blocks;
  final ValueChanged<HomeAction> onAction;
  final Key Function(String blockId)? keyForBlock;
  final ScrollController? scrollController;
  final ValueChanged<String>? onCatalogDemand;

  @override
  Widget build(BuildContext context) {
    final List<HomeBlock> enabledBlocks = blocks
        .where(
          (HomeBlock block) =>
              block.enabled &&
              // Hydration has completed here. A successful collection with
              // no matches must not reserve a carousel's height or frame
              // spacing. Failed requests remain CatalogUnavailableBlock so
              // their retry action stays visible.
              (AppConfig.isCmsPreview ||
                  switch (block) {
                    ProductCarouselBlock products => products.items.isNotEmpty,
                    ProductGridBlock products => products.items.isNotEmpty,
                    _ => true,
                  }),
        )
        .toList(growable: false);

    if (enabledBlocks.isEmpty) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: _EmptyHomeLayoutState(),
      );
    }

    Widget buildBlock(HomeBlock block) {
      Widget child = PreviewEditRegion(
        page: 'home',
        target: block.id,
        child: HomeBlockFrame(
          block: block,
          child: AppConfig.isCmsPreview && _emptyProductSection(block)
              ? _PreviewEmptyProducts(block: block)
              : block is ProductGridBlock &&
                    (block.loadAll || block.catalogSettings != null) &&
                    scrollController != null
              ? KidsHomeProductFeed(
                  block: block,
                  scrollController: scrollController!,
                  onAction: onAction,
                )
              : HomeBlockFactory.create(block: block, onAction: onAction),
        ),
      );
      if (block is CatalogLoadingBlock &&
          scrollController != null &&
          onCatalogDemand != null) {
        child = _CatalogDemandRegion(
          controller: scrollController!,
          onDemand: () => onCatalogDemand!(block.id),
          child: child,
        );
      }
      return KeyedSubtree(
        key: keyForBlock?.call(block.id) ?? ValueKey<String>(block.id),
        child: child,
      );
    }

    // Editor selection needs exact geometry for distant sections immediately.
    // Sliver adapters keep all section keys mounted without guessing offsets.
    // Installed apps retain the lazy list and its normal memory behavior.
    if (AppConfig.isCmsPreview) {
      return SliverMainAxisGroup(
        slivers: [
          for (final block in enabledBlocks)
            SliverToBoxAdapter(child: buildBlock(block)),
        ],
      );
    }
    return SliverList.builder(
      itemCount: enabledBlocks.length,
      itemBuilder: (_, index) => buildBlock(enabledBlocks[index]),
    );
  }
}

class _CatalogDemandRegion extends StatefulWidget {
  const _CatalogDemandRegion({
    required this.controller,
    required this.onDemand,
    required this.child,
  });

  final ScrollController controller;
  final VoidCallback onDemand;
  final Widget child;

  @override
  State<_CatalogDemandRegion> createState() => _CatalogDemandRegionState();
}

class _CatalogDemandRegionState extends State<_CatalogDemandRegion> {
  double? _previousOffset;
  bool _movingForward = false;
  bool _checkScheduled = false;
  bool _routeVisible = true;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(_CatalogDemandRegion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_onScroll);
    widget.controller.addListener(_onScroll);
    _previousOffset = null;
    _movingForward = false;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    if (!widget.controller.hasClients) return;
    final offset = widget.controller.offset;
    _movingForward = offset > (_previousOffset ?? offset);
    _previousOffset = offset;
    _scheduleCheck();
  }

  void _scheduleCheck() {
    if (_checkScheduled || !_routeVisible) return;
    _checkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkScheduled = false;
      if (!mounted || !_routeVisible || !widget.controller.hasClients) return;
      _previousOffset ??= widget.controller.offset;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return;
      final Object? viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport is! RenderBox || !viewport.hasSize) return;
      final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
      // Include a row mounted mid-gesture, before its first scroll event.
      final forward =
          widget.controller.position.userScrollDirection ==
          ScrollDirection.reverse;
      final lead = forward
          ? (viewport.size.height * 1.25).clamp(240.0, 960.0)
          : (_movingForward ? 240.0 : 0.0);
      if (top + box.size.height > 0 && top < viewport.size.height + lead) {
        widget.onDemand();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _routeVisible =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        TickerMode.valuesOf(context).enabled;
    _scheduleCheck();
    return widget.child;
  }
}

bool _emptyProductSection(HomeBlock block) => switch (block) {
  ProductCarouselBlock products => products.items.isEmpty,
  ProductGridBlock products => products.items.isEmpty,
  _ => false,
};

// Keep an editor target even when its collection is empty or still loading.
// This is editor-only: installed apps continue to omit empty collections.
class _PreviewEmptyProducts extends StatelessWidget {
  const _PreviewEmptyProducts({required this.block});

  final HomeBlock block;

  @override
  Widget build(BuildContext context) {
    final title = switch (block) {
      ProductCarouselBlock products => products.title,
      ProductGridBlock products => products.title,
      _ => null,
    };
    final arabic = Directionality.of(context) == TextDirection.rtl;
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title?.trim().isNotEmpty == true
                ? title!
                : (arabic ? 'المنتجات' : 'Products'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(minHeight: 104),
            padding: const EdgeInsets.all(16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              border: Border.all(color: colors.outlineVariant),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              arabic
                  ? 'لا توجد منتجات متاحة للمعاينة في هذا القسم حاليًا.'
                  : 'No products are available to preview in this section yet.',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyHomeLayoutState extends StatelessWidget {
  const _EmptyHomeLayoutState();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.widgets_outlined,
              size: 56,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'لا توجد أقسام متاحة حاليًا',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'ستظهر محتويات الصفحة الرئيسية هنا عند توفرها.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
