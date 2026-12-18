import 'package:mobishop_store_app/shared/widgets/product/store_product_card_data.dart';
import 'package:mobishop_store_app/features/catalog/presentation/widgets/catalog_product_grid.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/shared/widgets/product/shared_product_card_provider.dart';
import 'shared_home_product_collection.dart';
import 'quick_links_carousel.dart';
import 'package:flutter/gestures.dart';
import 'package:mobishop_store_app/features/search/presentation/voice_search_dialog.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/preview_edit_region.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/shared/widgets/common/image_page_scroll_physics.dart';
import '../providers/home_providers.dart' show isNativeWooHome;
import 'package:mobishop_store_app/shared/widgets/common/carousel_arrow_layout.dart';
import 'package:flutter/services.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_frame.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_badge.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_card.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_quick_add_appearance.dart';
import 'package:mobishop_store_app/shared/widgets/product/product_wishlist_appearance.dart';
import 'package:video_player/video_player.dart';

// Repeater rows use the same order as the editor's [settings][items] fields.
// Keep the stable block ID as the fallback for catalog-generated collections.
Widget _editableHomeRow<T>(HomeBlock block, List<T> rows, T row, Widget child) {
  if (!AppConfig.isCmsPreview) return child;
  final index = rows.indexOf(row);
  if (index < 0) return child;
  return PreviewEditRegion(
    page: 'home',
    target: block.id,
    item: 'row_$index',
    child: child,
  );
}

class AppHeaderBlockWidget extends StatelessWidget {
  const AppHeaderBlockWidget({
    required this.block,
    required this.onAction,
    super.key,
  });

  final AppHeaderBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) {
    final double responsive = HomeResponsiveScope.of(context);
    final Color titleColor = _parseHexColor(
      block.titleColor,
      fallback: Theme.of(context).colorScheme.onSurface,
    );
    final Color iconColor = _parseHexColor(
      block.iconColor,
      fallback: Theme.of(context).colorScheme.onSurface,
    );
    final Widget identity = block.logoUrl != null
        ? AppNetworkImage(
            decodeAtDisplaySize: true,
            imageUrl: block.logoUrl!,
            trimTransparentPadding: true,
            height: block.logoHeight * responsive,
            fit: BoxFit.contain,
            semanticLabel: block.title,
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: block.layout == 'center'
                ? CrossAxisAlignment.center
                : block.layout == 'end'
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                block.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: titleColor,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (block.subtitle != null)
                Text(
                  block.subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: titleColor.withValues(alpha: 0.72),
                  ),
                ),
            ],
          );

    final Color iconBackground = _parseHexColor(
      block.iconBackground,
      fallback: Colors.transparent,
    );
    Widget actionButton({
      required String tooltip,
      required IconData icon,
      required VoidCallback onTap,
      double? size,
      String? label,
    }) {
      return Tooltip(
        message: tooltip,
        child: Material(
          color: iconBackground,
          borderRadius: BorderRadius.circular(block.iconRadius * responsive),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(block.iconRadius * responsive),
            child: Padding(
              padding: EdgeInsets.all(7 * responsive),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    icon,
                    size: (size ?? block.iconSize) * responsive,
                    color: iconColor,
                  ),
                  if (label != null && label.isNotEmpty)
                    Text(
                      label,
                      maxLines: 1,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: iconColor,
                        fontSize: 9 * responsive,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final List<Widget> actions = <Widget>[];
    void addAction(Widget action) {
      if (actions.isNotEmpty) {
        actions.add(SizedBox(width: block.iconGap * responsive));
      }
      actions.add(action);
    }

    if (block.showAccount) {
      addAction(
        actionButton(
          tooltip: 'حسابي',
          icon: block.accountStyle == 'filled'
              ? Icons.person_rounded
              : block.accountStyle == 'avatar'
              ? Icons.account_circle_rounded
              : Icons.person_outline_rounded,
          size: block.accountIconSize,
          label: block.showAccountLabel ? block.accountLabel : null,
          onTap: () =>
              onAction(const HomeAction(type: 'account', value: 'account')),
        ),
      );
    }
    if (block.showWishlist) {
      addAction(
        actionButton(
          tooltip: 'المفضلة',
          icon: Icons.favorite_border_rounded,
          onTap: () =>
              onAction(const HomeAction(type: 'wishlist', value: 'wishlist')),
        ),
      );
    }
    if (block.showSearch && block.searchStyle == 'icon') {
      addAction(
        actionButton(
          tooltip: 'البحث',
          icon: Icons.search_rounded,
          onTap: () => onAction(const HomeAction(type: 'search', value: '')),
        ),
      );
    }
    if (block.showCart) {
      addAction(
        actionButton(
          tooltip: 'السلة',
          icon: Icons.shopping_bag_outlined,
          onTap: () => onAction(const HomeAction(type: 'cart', value: 'cart')),
        ),
      );
    }

    final Widget topRow = block.layout == 'center'
        ? Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 112 * responsive),
                child: identity,
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Row(mainAxisSize: MainAxisSize.min, children: actions),
              ),
            ],
          )
        : Row(
            mainAxisAlignment: block.layout == 'end'
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            children: <Widget>[
              Expanded(child: identity),
              ...actions,
            ],
          );
    final Color backgroundColor = _parseHexColor(
      block.backgroundColor,
      fallback: Theme.of(context).colorScheme.surface,
    );
    final double configuredHeight = block.height * responsive;
    final double effectiveHeight =
        block.showSearch && block.searchStyle == 'bar'
        ? configuredHeight < 96 * responsive
              ? 96 * responsive
              : configuredHeight
        : configuredHeight;

    final List<BoxShadow> shadows = block.shadow == 'none'
        ? const <BoxShadow>[]
        : <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(
                alpha: block.shadow == 'strong' ? 0.18 : 0.08,
              ),
              blurRadius: block.shadow == 'strong' ? 14 : 7,
              offset: const Offset(0, 3),
            ),
          ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(block.borderRadius * responsive),
        boxShadow: shadows,
      ),
      child: SizedBox(
        key: Key('app-header-${block.id}'),
        height: effectiveHeight,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: block.horizontalPadding * responsive,
          ),
          child: Column(
            children: <Widget>[
              Expanded(child: topRow),
              if (block.showSearch && block.searchStyle == 'bar')
                Padding(
                  padding: EdgeInsets.only(bottom: 10 * responsive),
                  child: Material(
                    color: _parseHexColor(
                      block.searchBackground,
                      fallback: Theme.of(
                        context,
                      ).colorScheme.surfaceContainerHighest,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        block.searchRadius * responsive,
                      ),
                      side: BorderSide(
                        color: _parseHexColor(
                          block.searchBorderColor,
                          fallback: Colors.transparent,
                        ),
                        width: block.searchBorderWidth * responsive,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(
                        block.searchRadius * responsive,
                      ),
                      onTap: () =>
                          onAction(const HomeAction(type: 'search', value: '')),
                      child: SizedBox(
                        height: block.searchHeight * responsive,
                        child: Row(
                          children: <Widget>[
                            SizedBox(width: 12 * responsive),
                            Icon(
                              Icons.search_rounded,
                              size: 21 * responsive,
                              color: _parseHexColor(
                                block.searchIconColor,
                                fallback: iconColor,
                              ),
                            ),
                            SizedBox(width: 8 * responsive),
                            Expanded(
                              child: Text(
                                block.searchPlaceholder,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: _parseHexColor(
                                        block.searchTextColor,
                                        fallback: iconColor,
                                      ),
                                    ),
                              ),
                            ),
                            if (block.showVoiceSearch)
                              IconButton(
                                key: const Key('home-voice-search-button'),
                                tooltip:
                                    Localizations.localeOf(
                                          context,
                                        ).languageCode ==
                                        'ar'
                                    ? 'البحث بالصوت'
                                    : 'Voice search',
                                onPressed: () =>
                                    showVoiceCatalogSearch(context),
                                icon: Icon(
                                  Icons.mic_none_rounded,
                                  size: 20 * responsive,
                                  color: _parseHexColor(
                                    block.searchIconColor,
                                    fallback: iconColor,
                                  ),
                                ),
                              ),
                            if (block.showVoiceSearch)
                              SizedBox(width: 10 * responsive),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// Two adjacent promos share an 8 dp gap. HomeBlockFrame still applies the
// layout's own spacing around each block.
const double _promoVerticalInset = 4;

class HeroSliderBlockWidget extends StatefulWidget {
  const HeroSliderBlockWidget({
    required this.block,
    required this.onAction,
    super.key,
  });

  final HeroSliderBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  State<HeroSliderBlockWidget> createState() {
    return _HeroSliderBlockWidgetState();
  }
}

class _HeroSliderBlockWidgetState extends State<HeroSliderBlockWidget>
    with WidgetsBindingObserver {
  late final PageController _pageController;

  Timer? _autoPlayTimer;
  int _currentPage = 0;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();

    _pageController = PageController();
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _configureAutoPlay();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _configureAutoPlay();
  }

  @override
  void didUpdateWidget(covariant HeroSliderBlockWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    final bool configurationChanged =
        oldWidget.block.autoPlay != widget.block.autoPlay ||
        oldWidget.block.intervalMilliseconds !=
            widget.block.intervalMilliseconds ||
        oldWidget.block.items.length != widget.block.items.length;

    if (configurationChanged) {
      _configureAutoPlay();
    }

    if (_currentPage >= widget.block.items.length) {
      _currentPage = 0;
    }
  }

  void _configureAutoPlay() {
    _autoPlayTimer?.cancel();

    if (!mounted ||
        !_foreground ||
        !widget.block.autoPlay ||
        widget.block.items.length < 2 ||
        MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }

    _autoPlayTimer = Timer.periodic(
      Duration(milliseconds: widget.block.intervalMilliseconds),
      (_) {
        if (!mounted || !_pageController.hasClients) {
          return;
        }

        final box = context.findRenderObject();
        final visible =
            box is RenderBox &&
            box.hasSize &&
            (box.localToGlobal(Offset.zero) & box.size).overlaps(
              Offset.zero & MediaQuery.sizeOf(context),
            );
        if (!visible) return;

        final int nextPage = (_currentPage + 1) % widget.block.items.length;

        _pageController.animateToPage(
          nextPage,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
        );
      },
    );
  }

  @override
  void dispose() {
    _autoPlayTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: widget.block.horizontalPadding,
        vertical: _promoVerticalInset,
      ),
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: widget.block.aspectRatio,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(widget.block.borderRadius),
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  PageView.builder(
                    physics: isNativeWooHome
                        ? const ImagePageScrollPhysics()
                        : null,
                    scrollBehavior: const MaterialScrollBehavior().copyWith(
                      dragDevices: {
                        PointerDeviceKind.touch,
                        PointerDeviceKind.mouse,
                        PointerDeviceKind.stylus,
                        PointerDeviceKind.invertedStylus,
                        PointerDeviceKind.trackpad,
                      },
                    ),
                    controller: _pageController,
                    itemCount: widget.block.items.length,
                    onPageChanged: (int page) {
                      if (_currentPage == page) return;
                      setState(() => _currentPage = page);
                    },
                    itemBuilder: (BuildContext context, int index) {
                      final HeroSlide slide = widget.block.items[index];
                      return _HeroSlideCard(
                        slide: slide,
                        block: widget.block,
                        onAction: widget.onAction,
                      );
                    },
                  ),
                  if (widget.block.showIndicators &&
                      widget.block.items.length > 1 &&
                      widget.block.indicatorPosition == 'image_bottom')
                    Positioned(
                      right: 0,
                      bottom: 12,
                      left: 0,
                      child: _indicators(colorScheme, insideImage: true),
                    ),
                ],
              ),
            ),
          ),
          if (widget.block.showIndicators &&
              widget.block.items.length > 1 &&
              widget.block.indicatorPosition == 'below') ...[
            const SizedBox(height: 6),
            _indicators(colorScheme),
          ],
        ],
      ),
    );
  }

  Widget _indicators(ColorScheme colors, {bool insideImage = false}) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: List<Widget>.generate(widget.block.items.length, (int index) {
      final bool selected = index == _currentPage;
      return AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        width: selected && widget.block.indicatorStyle == 'pill' ? 22 : 7,
        height: 7,
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: selected
              ? (insideImage ? Colors.white : colors.primary)
              : (insideImage
                    ? Colors.white.withValues(alpha: 0.55)
                    : colors.outlineVariant),
          borderRadius: BorderRadius.circular(999),
          boxShadow: insideImage
              ? const <BoxShadow>[
                  BoxShadow(color: Colors.black26, blurRadius: 4),
                ]
              : null,
        ),
      );
    }),
  );
}

class _HeroSlideCard extends StatelessWidget {
  const _HeroSlideCard({
    required this.slide,
    required this.block,
    required this.onAction,
  });

  final HeroSlide slide;
  final HeroSliderBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) {
    final HomeAction? action = slide.action;

    final view = Semantics(
      button: action != null,
      label: slide.title ?? slide.subtitle,
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: InkWell(
          onTap: action == null
              ? null
              : () {
                  onAction(action);
                },
          child: Stack(
            fit: StackFit.expand,
            children: [
              AppNetworkImage(
                decodeAtDisplaySize: true,
                imageUrl: slide.imageUrl,
                fit: block.imageFit == 'contain'
                    ? BoxFit.contain
                    : BoxFit.cover,
                semanticLabel: slide.title ?? slide.subtitle,
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: block.overlayPosition == 'end'
                        ? Alignment.centerLeft
                        : Alignment.centerRight,
                    end: block.overlayPosition == 'end'
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    colors: <Color>[
                      Colors.black.withValues(
                        alpha: (block.overlayStrength / 210)
                            .clamp(0.0, 0.35)
                            .toDouble(),
                      ),
                      Colors.black.withValues(
                        alpha: (block.overlayStrength / 520)
                            .clamp(0.0, 0.16)
                            .toDouble(),
                      ),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
              if (slide.title != null ||
                  slide.subtitle != null ||
                  slide.buttonLabel != null)
                Align(
                  alignment: switch (block.overlayPosition) {
                    'center' => Alignment.center,
                    'end' => Alignment.centerLeft,
                    _ => Alignment.centerRight,
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 255),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: block.overlayPosition == 'center'
                            ? CrossAxisAlignment.center
                            : block.overlayPosition == 'end'
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.start,
                        children: [
                          if (slide.title != null)
                            Text(
                              slide.title!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(
                                    color: _parseHexColor(
                                      block.textColor,
                                      fallback: Colors.white,
                                    ),
                                    fontWeight: FontWeight.w900,
                                    height: 1.25,
                                  ),
                            ),
                          if (slide.subtitle != null) ...[
                            const SizedBox(height: 7),
                            Text(
                              slide.subtitle!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: _parseHexColor(
                                      block.textColor,
                                      fallback: const Color(0xFFF3F3F3),
                                    ).withValues(alpha: 0.92),
                                    height: 1.4,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              if (slide.buttonLabel != null)
                Align(
                  alignment: switch (slide.buttonPosition) {
                    'left' => Alignment.centerLeft,
                    'center' => Alignment.center,
                    'right' => Alignment.centerRight,
                    _ => Alignment.bottomCenter,
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: _parseHexColor(
                          block.textColor,
                          fallback: Colors.white,
                        ),
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x1F000000),
                            blurRadius: 4,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 8,
                        ),
                        child: Text(
                          slide.buttonLabel!,
                          style: const TextStyle(
                            color: Color(0xFF1F2933),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return _editableHomeRow(block, block.items, slide, view);
  }
}

class CategoryGridBlockWidget extends StatelessWidget {
  const CategoryGridBlockWidget({
    required this.block,
    required this.onAction,
    super.key,
  });

  final CategoryGridBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) {
    final int columns = block.columns.clamp(2, 6).toInt();
    final bool compact = block.layout == 'compact';
    final bool cards = block.layout == 'cards';

    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 4 : 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (block.title != null)
            HomeBlockTitle(
              title: block.title!,
              showAction: false,
              actionLabel: '',
              onPressed: null,
            ),
          if (block.subtitle != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(
                block.subtitle!,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ),
          if (block.layout == 'carousel')
            SizedBox(
              height: block.imageSize + (block.showNames ? 48 : 8),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: block.items.length,
                separatorBuilder: (_, _) => SizedBox(width: block.gap),
                itemBuilder: (BuildContext context, int index) {
                  return SizedBox(
                    width: block.imageSize + 12,
                    child: _CategoryBlockCard(
                      item: block.items[index],
                      block: block,
                      imageSize: block.imageSize,
                      onAction: onAction,
                    ),
                  );
                },
              ),
            )
          else if (block.layout == 'full_width_banners')
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                children: block.items
                    .map(
                      (CategoryItem item) => Padding(
                        padding: EdgeInsets.only(bottom: block.rowGap),
                        child: _CategoryBannerCard(
                          item: item,
                          block: block,
                          onAction: onAction,
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),
            )
          else if (block.layout == 'editorial_mosaic')
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: _CategoryEditorialMosaic(block: block, onAction: onAction),
            )
          else
            Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12),
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final double spacing = compact ? block.gap / 2 : block.gap;
                  // Floor the computed width so floating-point rounding never
                  // pushes the last item onto a new row (for example 3 columns
                  // becoming 2 + 2 + 1 inside the narrow CMS phone preview).
                  final double itemWidth =
                      ((constraints.maxWidth - ((columns - 1) * spacing)) /
                              columns)
                          .floorToDouble();
                  final double imageSize = block.imageSize < itemWidth - 8
                      ? block.imageSize
                      : itemWidth - 8;
                  return Wrap(
                    spacing: spacing,
                    runSpacing: compact ? block.rowGap / 2 : block.rowGap,
                    alignment: switch (block.itemsAlignment) {
                      'left' =>
                        Directionality.of(context) == TextDirection.rtl
                            ? WrapAlignment.end
                            : WrapAlignment.start,
                      'center' => WrapAlignment.center,
                      _ =>
                        Directionality.of(context) == TextDirection.rtl
                            ? WrapAlignment.start
                            : WrapAlignment.end,
                    },
                    textDirection: Directionality.of(context),
                    children: block.items
                        .map(
                          (CategoryItem item) => SizedBox(
                            width: itemWidth,
                            height:
                                imageSize +
                                (block.showNames ? (compact ? 36 : 45) : 4) +
                                (cards ? 14 : 0),
                            child: _CategoryBlockCard(
                              item: item,
                              block: block,
                              imageSize: compact ? imageSize * .82 : imageSize,
                              forceRounded: cards,
                              onAction: onAction,
                            ),
                          ),
                        )
                        .toList(growable: false),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _CategoryEditorialMosaic extends StatelessWidget {
  const _CategoryEditorialMosaic({required this.block, required this.onAction});
  final CategoryGridBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) {
    if (block.items.isEmpty) return const SizedBox.shrink();
    final CategoryItem featured = block.items.first;
    final List<CategoryItem> secondary = block.items
        .skip(1)
        .take(2)
        .toList(growable: false);
    final List<CategoryItem> remaining = block.items
        .skip(3)
        .toList(growable: false);
    return Column(
      children: <Widget>[
        SizedBox(
          height: 220,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                flex: 2,
                child: _CategoryMosaicTile(
                  item: featured,
                  block: block,
                  onAction: onAction,
                  featured: true,
                ),
              ),
              if (secondary.isNotEmpty) SizedBox(width: block.gap),
              if (secondary.isNotEmpty)
                Expanded(
                  child: Column(
                    children: secondary
                        .map(
                          (CategoryItem item) => Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                bottom: item == secondary.last ? 0 : block.gap,
                              ),
                              child: _CategoryMosaicTile(
                                item: item,
                                block: block,
                                onAction: onAction,
                              ),
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
                ),
            ],
          ),
        ),
        if (remaining.isNotEmpty) ...<Widget>[
          SizedBox(height: block.rowGap),
          Wrap(
            spacing: block.gap,
            runSpacing: block.rowGap,
            alignment: WrapAlignment.end,
            textDirection: TextDirection.ltr,
            children: remaining
                .map(
                  (CategoryItem item) => SizedBox(
                    width: 110,
                    height: 130,
                    child: _CategoryMosaicTile(
                      item: item,
                      block: block,
                      onAction: onAction,
                    ),
                  ),
                )
                .toList(growable: false),
          ),
        ],
      ],
    );
  }
}

class _CategoryMosaicTile extends StatelessWidget {
  const _CategoryMosaicTile({
    required this.item,
    required this.block,
    required this.onAction,
    this.featured = false,
  });
  final CategoryItem item;
  final CategoryGridBlock block;
  final ValueChanged<HomeAction> onAction;
  final bool featured;

  @override
  Widget build(BuildContext context) =>
      _editableHomeRow(block, block.items, item, _tile(context));

  Widget _tile(BuildContext context) => Material(
    clipBehavior: Clip.antiAlias,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      onTap: item.action == null ? null : () => onAction(item.action!),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          AppNetworkImage(
            decodeAtDisplaySize: true,
            imageUrl: item.imageUrl,
            fit: BoxFit.cover,
            semanticLabel: item.name,
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Colors.transparent, Color(0x99000000)],
              ),
            ),
          ),
          if (block.showNames)
            Align(
              alignment: Alignment.bottomRight,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  item.name,
                  maxLines: featured ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: featured ? block.labelSize + 2 : block.labelSize,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _CategoryBannerCard extends StatelessWidget {
  const _CategoryBannerCard({
    required this.item,
    required this.block,
    required this.onAction,
  });
  final CategoryItem item;
  final CategoryGridBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) =>
      _editableHomeRow(block, block.items, item, _tile(context));

  Widget _tile(BuildContext context) => Material(
    clipBehavior: Clip.antiAlias,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      onTap: item.action == null ? null : () => onAction(item.action!),
      child: AspectRatio(
        aspectRatio: 2.6,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            AppNetworkImage(
              decodeAtDisplaySize: true,
              imageUrl: item.imageUrl,
              fit: BoxFit.cover,
              semanticLabel: item.name,
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: <Color>[Colors.transparent, Color(0x99000000)],
                ),
              ),
            ),
            if (block.showNames)
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    item.name,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: block.labelSize + 2,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _CategoryBlockCard extends StatelessWidget {
  const _CategoryBlockCard({
    required this.item,
    required this.block,
    required this.imageSize,
    required this.onAction,
    this.forceRounded = false,
  });

  final CategoryItem item;
  final CategoryGridBlock block;
  final double imageSize;
  final ValueChanged<HomeAction> onAction;
  final bool forceRounded;

  @override
  Widget build(BuildContext context) {
    final BorderRadius radius = switch (block.imageShape) {
      'circle' => BorderRadius.circular(imageSize / 2),
      'square' => BorderRadius.zero,
      _ => BorderRadius.circular(18),
    };
    final Widget content = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ClipRRect(
          borderRadius: radius,
          child: AppNetworkImage(
            decodeAtDisplaySize: true,
            imageUrl: item.imageUrl,
            width: imageSize,
            height: imageSize,
            fit: BoxFit.cover,
            semanticLabel: item.name,
          ),
        ),
        if (block.showNames) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _parseHexColor(
                block.labelColor,
                fallback: Theme.of(context).colorScheme.onSurface,
              ),
              fontSize: block.labelSize,
              fontWeight:
                  FontWeight.values[(block.labelWeight ~/ 100 - 1).clamp(3, 6)],
            ),
          ),
        ],
      ],
    );
    final view = Material(
      color: forceRounded ? Colors.white : Colors.transparent,
      elevation: forceRounded ? 2 : 0,
      shadowColor: const Color(0x241F2933),
      borderRadius: forceRounded ? BorderRadius.circular(18) : radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: forceRounded ? BorderRadius.circular(18) : radius,
        onTap: item.action == null ? null : () => onAction(item.action!),
        child: Padding(
          padding: forceRounded ? const EdgeInsets.all(7) : EdgeInsets.zero,
          child: content,
        ),
      ),
    );
    return _editableHomeRow(block, block.items, item, view);
  }
}

// Square artwork may include baked lettering beneath the product. Keep its full
// vertical canvas while content scale trims only the horizontal canvas edges.
double _quickArtworkScale(BuildContext context, QuickLinksBlock block) {
  if (block.imageShape != 'square') return 1;
  return (HomeResponsiveScope.of(context) / homeResponsiveScale(context))
      .clamp(0.8, 1.2)
      .toDouble();
}

class QuickLinksBlockWidget extends StatelessWidget {
  const QuickLinksBlockWidget({
    required this.block,
    required this.onAction,
    super.key,
  });

  final QuickLinksBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) {
    final double itemSize =
        block.itemSize *
        (block.imageShape == 'square'
            ? homeResponsiveScale(context)
            : HomeResponsiveScope.of(context));
    final double gap = block.gap * homeResponsiveScale(context);
    final Widget content = block.layout == 'service'
        ? _ServiceLinks(block: block, onAction: onAction)
        : block.layout == 'grid'
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final int effectiveColumns = block.items.isEmpty
                    ? block.columns
                    : block.items.length.clamp(1, block.columns);
                final double availableItemWidth =
                    (constraints.maxWidth - ((effectiveColumns - 1) * gap)) /
                    effectiveColumns;
                final double gridItemSize = availableItemWidth < 1
                    ? 1
                    : availableItemWidth < itemSize
                    ? availableItemWidth
                    : itemSize;

                final double artworkItemSize = block.imageShape == 'square'
                    ? itemSize
                    : gridItemSize;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: block.items.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: effectiveColumns,
                    crossAxisSpacing: gap,
                    mainAxisSpacing: gap,
                    mainAxisExtent:
                        artworkItemSize * _quickArtworkScale(context, block) +
                        (block.showLabels ? 48 : 4),
                  ),
                  itemBuilder: (BuildContext context, int index) {
                    return _QuickLinkCard(
                      item: block.items[index],
                      block: block,
                      itemSize: gridItemSize,
                      artworkItemSize: artworkItemSize,
                      onAction: onAction,
                    );
                  },
                );
              },
            ),
          )
        : LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final outsideSides =
                  block.showArrows &&
                  block.arrowPlacement == 'outside' &&
                  block.arrowPosition == 'sides' &&
                  block.items.length > block.columns;
              final sideInset = outsideSides
                  ? CarouselArrowLayout.outsideSideWidth(
                      block.arrowSize,
                      gap: block.arrowGap,
                    )
                  : 16.0;
              final double contentWidth = (constraints.maxWidth - sideInset * 2)
                  .clamp(0, double.infinity)
                  .toDouble();
              final int effectiveColumns = block.items.isEmpty
                  ? block.columns
                  : block.items.length.clamp(1, block.columns);
              final double maximumGap = effectiveColumns > 1
                  ? ((contentWidth - effectiveColumns) / (effectiveColumns - 1))
                        .clamp(0, double.infinity)
                        .toDouble()
                  : 0;
              final double rowGap = gap < maximumGap ? gap : maximumGap;
              final double itemWidth =
                  ((contentWidth - (effectiveColumns - 1) * rowGap) /
                          effectiveColumns)
                      .clamp(0, double.infinity)
                      .toDouble();
              // Outside arrows fit the complete canvas; other layouts retain their requested zoom.
              final double rowItemSize = itemSize < itemWidth
                  ? itemSize
                  : itemWidth;
              final double artworkItemSize =
                  outsideSides && block.imageShape == 'square'
                  ? itemSize
                        .clamp(
                          0,
                          rowItemSize / _quickArtworkScale(context, block),
                        )
                        .toDouble()
                  : block.imageShape == 'square'
                  ? itemSize
                  : rowItemSize;
              return QuickLinksCarousel(
                block: block,
                contentPadding: outsideSides ? 0 : 16,
                height:
                    artworkItemSize * _quickArtworkScale(context, block) +
                    (block.showLabels ? 54 : 8),
                itemWidth: itemWidth,
                gap: rowGap,
                itemBuilder: (BuildContext context, int index) => SizedBox(
                  width: itemWidth,
                  child: _QuickLinkCard(
                    item: block.items[index],
                    block: block,
                    itemSize: rowItemSize,
                    artworkItemSize: artworkItemSize,
                    onAction: onAction,
                  ),
                ),
              );
            },
          );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (block.title != null)
            HomeBlockTitle(
              title: block.title!,
              showAction: false,
              actionLabel: '',
              onPressed: null,
            ),
          if (block.subtitle != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(
                block.subtitle!,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          content,
        ],
      ),
    );
  }
}

class _QuickLinkCard extends StatelessWidget {
  const _QuickLinkCard({
    required this.item,
    required this.block,
    required this.itemSize,
    required this.onAction,
    required this.artworkItemSize,
  });

  final QuickLinkItem item;
  final QuickLinksBlock block;
  final double itemSize;
  final double artworkItemSize;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) {
    // Square assets keep their requested canvas scale. Only their outside
    // horizontal canvas is clipped to the column-sized visual and touch slot.
    final double artworkSize =
        artworkItemSize * _quickArtworkScale(context, block);
    final BorderRadius radius = switch (block.imageShape) {
      'circle' => BorderRadius.circular(itemSize / 2),
      'square' => BorderRadius.zero,
      _ => BorderRadius.circular(18),
    };
    final Color labelColor = _parseHexColor(
      block.labelColor,
      fallback: Theme.of(context).colorScheme.onSurface,
    );
    final view = Semantics(
      button: item.action != null,
      label: item.label,
      child: InkWell(
        borderRadius: radius,
        onTap: item.action == null ? null : () => onAction(item.action!),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ClipRRect(
              borderRadius: radius,
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: SizedBox(
                  width: itemSize,
                  height: artworkSize,
                  child: ClipRect(
                    child: OverflowBox(
                      minWidth: artworkSize,
                      maxWidth: artworkSize,
                      minHeight: artworkSize,
                      maxHeight: artworkSize,
                      child: AppNetworkImage(
                        decodeAtDisplaySize: true,
                        retryOnTap: item.action == null,
                        imageUrl: item.imageUrl,
                        width: artworkSize,
                        height: artworkSize,
                        fit: BoxFit.cover,
                        semanticLabel: item.label,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (block.showLabels) ...<Widget>[
              const SizedBox(height: 7),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: labelColor,
                  fontSize: block.labelSize,
                  fontWeight: FontWeight
                      .values[(block.labelWeight ~/ 100 - 1).clamp(3, 6)],
                ),
              ),
              if (item.subtitle != null)
                Text(
                  item.subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ],
        ),
      ),
    );
    return _editableHomeRow(block, block.items, item, view);
  }
}

class _ServiceLinks extends StatelessWidget {
  const _ServiceLinks({required this.block, required this.onAction});

  final QuickLinksBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) {
    const List<IconData> icons = <IconData>[
      Icons.chat_bubble_outline_rounded,
      Icons.headset_mic_outlined,
      Icons.help_outline_rounded,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: List<Widget>.generate(block.items.length, (int index) {
          final QuickLinkItem item = block.items[index];
          final link = InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: item.action == null ? null : () => onAction(item.action!),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Column(
                children: <Widget>[
                  Icon(
                    icons[index % icons.length],
                    size: 30,
                    color: const Color(0xFF303038),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    item.label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (item.subtitle != null) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle!,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 9.5,
                        height: 1.2,
                        color: Color(0xFF6C6C74),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
          return Expanded(
            child: _editableHomeRow(block, block.items, item, link),
          );
        }),
      ),
    );
  }
}

class BannerGridBlockWidget extends StatelessWidget {
  const BannerGridBlockWidget({
    required this.block,
    required this.onAction,
    super.key,
  });

  final BannerGridBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) {
    final Widget content = switch (block.layout) {
      'featured' => _buildFeatured(),
      'mosaic' => _buildMosaic(),
      'carousel' => _buildCarousel(),
      _ => _buildEqualGrid(),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (block.title != null)
            HomeBlockTitle(
              title: block.title!,
              showAction: false,
              actionLabel: '',
              onPressed: null,
            ),
          if (block.subtitle != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(block.subtitle!),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: content,
          ),
        ],
      ),
    );
  }

  Widget _buildEqualGrid() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: block.items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: block.columns,
        crossAxisSpacing: block.gap,
        mainAxisSpacing: block.gap,
        childAspectRatio: block.aspectRatio,
      ),
      itemBuilder: (_, int index) => _tile(block.items[index]),
    );
  }

  Widget _buildCarousel() {
    return SizedBox(
      height: 178,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: block.items.length,
        separatorBuilder: (_, _) => SizedBox(width: block.gap),
        itemBuilder: (_, int index) => SizedBox(
          width: 224,
          child: AspectRatio(
            aspectRatio: block.aspectRatio,
            child: _tile(block.items[index]),
          ),
        ),
      ),
    );
  }

  Widget _buildFeatured() {
    if (block.items.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      children: <Widget>[
        AspectRatio(
          aspectRatio: block.aspectRatio * 2,
          child: _tile(block.items.first),
        ),
        if (block.items.length > 1) ...<Widget>[
          SizedBox(height: block.gap),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: block.items.length - 1,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: block.columns,
              crossAxisSpacing: block.gap,
              mainAxisSpacing: block.gap,
              childAspectRatio: block.aspectRatio,
            ),
            itemBuilder: (_, int index) => _tile(block.items[index + 1]),
          ),
        ],
      ],
    );
  }

  Widget _buildMosaic() {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double halfWidth = (constraints.maxWidth - block.gap) / 2;
        return Wrap(
          spacing: block.gap,
          runSpacing: block.gap,
          children: List<Widget>.generate(block.items.length, (int index) {
            final bool wide = index % 3 == 0;
            return SizedBox(
              width: wide ? constraints.maxWidth : halfWidth,
              child: AspectRatio(
                aspectRatio: wide ? block.aspectRatio * 2 : block.aspectRatio,
                child: _tile(block.items[index]),
              ),
            );
          }),
        );
      },
    );
  }

  Widget _tile(BannerGridItem item) {
    return _BannerGridTile(item: item, block: block, onAction: onAction);
  }
}

class _BannerGridTile extends StatelessWidget {
  const _BannerGridTile({
    required this.item,
    required this.block,
    required this.onAction,
  });

  final BannerGridItem item;
  final BannerGridBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) {
    final Color textColor = _parseHexColor(
      block.textColor,
      fallback: Colors.white,
    );
    final Color buttonColor = _parseHexColor(
      block.buttonColor,
      fallback: Colors.white,
    );
    final Color buttonTextColor = _parseHexColor(
      block.buttonTextColor,
      fallback: Colors.black,
    );
    final view = ClipRRect(
      borderRadius: BorderRadius.circular(block.borderRadius),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: InkWell(
          onTap: item.action == null ? null : () => onAction(item.action!),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              AppNetworkImage(
                decodeAtDisplaySize: true,
                imageUrl: item.imageUrl,
                fit: block.imageFit == 'contain'
                    ? BoxFit.contain
                    : BoxFit.cover,
                semanticLabel: item.title ?? item.subtitle,
              ),
              if (item.title != null ||
                  item.subtitle != null ||
                  item.buttonLabel != null)
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        Colors.transparent,
                        Colors.black.withValues(
                          alpha: block.overlayStrength / 100,
                        ),
                      ],
                    ),
                  ),
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          if (item.title != null)
                            Text(
                              item.title!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: textColor,
                                    fontWeight: FontWeight.w900,
                                  ),
                            ),
                          if (item.subtitle != null)
                            Text(
                              item.subtitle!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: textColor),
                            ),
                          if (item.buttonLabel != null) ...<Widget>[
                            const SizedBox(height: 8),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: buttonColor,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                child: Text(
                                  item.buttonLabel!,
                                  style: TextStyle(
                                    color: buttonTextColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return _editableHomeRow(block, block.items, item, view);
  }
}

class ImageBannerBlockWidget extends StatelessWidget {
  const ImageBannerBlockWidget({
    required this.block,
    required this.onAction,
    super.key,
  });

  final ImageBannerBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) {
    final HomeAction? action = block.action;
    final Color textColor = _parseHexColor(
      block.textColor,
      fallback: Colors.white,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: _promoVerticalInset,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(block.borderRadius),
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: InkWell(
            onTap: action == null ? null : () => onAction(action),
            child: AspectRatio(
              aspectRatio: block.aspectRatio,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  AppNetworkImage(
                    decodeAtDisplaySize: true,
                    imageUrl: block.imageUrl,
                    fit: block.imageFit == 'contain'
                        ? BoxFit.contain
                        : BoxFit.cover,
                    semanticLabel: block.semanticLabel,
                  ),
                  if (block.title != null ||
                      block.subtitle != null ||
                      block.buttonLabel != null)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: <Color>[
                            Colors.transparent,
                            Colors.black.withValues(
                              alpha: block.overlayStrength / 100,
                            ),
                          ],
                        ),
                      ),
                      child: Align(
                        alignment: Alignment.bottomRight,
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              if (block.title != null)
                                Text(
                                  block.title!,
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(
                                        color: textColor,
                                        fontWeight: FontWeight.w900,
                                      ),
                                ),
                              if (block.subtitle != null)
                                Text(
                                  block.subtitle!,
                                  style: TextStyle(color: textColor),
                                ),
                              if (block.buttonLabel != null) ...<Widget>[
                                const SizedBox(height: 10),
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: textColor,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 7,
                                    ),
                                    child: Text(
                                      block.buttonLabel!,
                                      style: const TextStyle(
                                        color: Color(0xFF1F2933),
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ProductCarouselBlockWidget extends ConsumerWidget {
  const ProductCarouselBlockWidget({
    required this.block,
    required this.onAction,
    this.scrollController,
    this.trailingItem,
    super.key,
  });

  final ProductCarouselBlock block;
  final ScrollController? scrollController;
  final Widget? trailingItem;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shared = ref.watch(sharedProductCardProvider);
    if (shared != null) {
      return SharedHomeProductCollection(
        items: block.items,
        settings: CmsPageComponent(
          id: shared.id,
          type: shared.type,
          enabled: shared.enabled,
          settings: {
            ...shared.settings,
            'show_name': block.showName,
            'show_price': block.showPrice,
            'show_regular_price': block.showRegularPrice,
            'show_rating': block.showRating,
            'show_badge': block.showBadge,
          },
        ),
        onAction: onAction,
        title: block.title,
        subtitle: block.subtitle,
        showViewAll: block.showViewAll,
        viewAllAction: block.viewAllAction,
        viewAllLabel: block.viewAllLabel,
        itemWidth: block.itemWidth,
        scrollController: scrollController,
        trailingItem: trailingItem,
      );
    }
    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: !block.showName && !block.showRating ? 8 : 10,
      ),
      child: Column(
        children: [
          if (block.title != null || block.showViewAll)
            HomeBlockTitle(
              title: block.title ?? '',
              showAction: block.showViewAll,
              actionLabel:
                  block.viewAllLabel ??
                  (Localizations.localeOf(context).languageCode == 'ar'
                      ? 'عرض الكل'
                      : 'View all'),
              onPressed: block.viewAllAction == null
                  ? null
                  : () {
                      onAction(block.viewAllAction!);
                    },
            ),
          if (block.subtitle != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(
                block.subtitle!,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          SizedBox(
            height:
                (block.itemWidth / block.imageRatio) +
                _homeProductContentHeight(
                  context,
                  items: block.items,
                  showName: block.showName,
                  showPrice: block.showPrice,
                  showRegularPrice: block.showRegularPrice,
                  showRating: block.showRating,
                  compact: true,
                  contentBottomPadding: block.contentBottomPadding,
                ),
            child: ListView.separated(
              controller: scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: block.items.length + (trailingItem == null ? 0 : 1),
              separatorBuilder: (BuildContext context, int index) {
                return const SizedBox(width: 12);
              },
              itemBuilder: (BuildContext context, int index) {
                if (index == block.items.length) {
                  return SizedBox(width: block.itemWidth, child: trailingItem!);
                }
                return SizedBox(
                  width: block.itemWidth,
                  child: _HomeProductCardAdapter(
                    product: block.items[index],
                    onAction: onAction,
                    compact: true,
                    cardStyle: block.cardStyle,
                    cardOutlineColor: block.cardOutlineColor,
                    cardOutlineWidth: block.cardOutlineWidth,
                    imageRatio: block.imageRatio,
                    cardRadius: block.cardRadius,
                    showName: block.showName,
                    showPrice: block.showPrice,
                    showRegularPrice: block.showRegularPrice,
                    showBadge: block.showBadge,
                    showRating: block.showRating,
                    quickAddEnabled: block.quickAddEnabled,
                    contentBottomPadding: block.contentBottomPadding,
                    imageSwipeEnabled: block.imageSwipeEnabled,
                    quickAddAppearance: block.quickAddAppearance,
                    wishlistAppearance: block.wishlistAppearance,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class ProductGridBlockWidget extends ConsumerWidget {
  const ProductGridBlockWidget({
    required this.block,
    required this.onAction,
    this.horizontalScrollController,
    this.trailingItem,
    super.key,
  });

  final ProductGridBlock block;
  final ScrollController? horizontalScrollController;
  final Widget? trailingItem;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (block.showViewAll && block.viewAllPosition == 'top')
        _viewAll(context),
      _buildProducts(context, ref),
      if (block.showViewAll && block.viewAllPosition != 'top')
        _viewAll(context),
    ],
  );

  Widget _viewAll(BuildContext context) {
    final shape = switch (block.viewAllShape) {
      'rectangle' => const RoundedRectangleBorder(),
      'rounded' => RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      _ => null,
    };
    final key = ValueKey('home-products-more-${block.id}');
    final onPressed = block.viewAllAction == null
        ? null
        : () => onAction(block.viewAllAction!);
    final label = Text(
      block.viewAllLabel ??
          (Localizations.localeOf(context).languageCode == 'ar'
              ? 'عرض الكل'
              : 'View all'),
    );
    final Widget button = switch (block.viewAllStyle) {
      'filled' => FilledButton(
        key: key,
        style: FilledButton.styleFrom(shape: shape ?? const StadiumBorder()),
        onPressed: onPressed,
        child: label,
      ),
      'outlined' => OutlinedButton(
        key: key,
        style: OutlinedButton.styleFrom(shape: shape ?? const StadiumBorder()),
        onPressed: onPressed,
        child: label,
      ),
      _ => TextButton(
        key: key,
        // Keep the original theme, font, colors and geometry for old/default data.
        style: shape == null ? null : TextButton.styleFrom(shape: shape),
        onPressed: onPressed,
        child: label,
      ),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: block.viewAllAlignment == 'center'
          ? Center(child: button)
          : Align(
              alignment: block.viewAllAlignment == 'end'
                  ? AlignmentDirectional.centerEnd
                  : AlignmentDirectional.centerStart,
              child: button,
            ),
    );
  }

  Widget _buildProducts(BuildContext context, WidgetRef ref) {
    final catalogSettings = block.catalogSettings;
    if (catalogSettings != null) {
      return Column(
        children: [
          if (block.title != null)
            HomeBlockTitle(
              title: block.title ?? '',
              showAction: false,
              actionLabel:
                  block.viewAllLabel ??
                  (Localizations.localeOf(context).languageCode == 'ar'
                      ? 'عرض الكل'
                      : 'View all'),
              onPressed: block.viewAllAction == null
                  ? null
                  : () => onAction(block.viewAllAction!),
            ),
          if (block.subtitle != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(block.subtitle!),
            ),
          CatalogProductGrid(
            sliver: false,
            pageLayout: ref.watch(cmsPageLayoutProvider('catalog')).value,
            items: block.items
                .map(StoreProductCardData.home)
                .toList(growable: false),
            settings: CmsPageComponent(
              id: block.id,
              type: 'product_grid',
              enabled: true,
              settings: catalogSettings,
            ),
            horizontal: block.layout == 'carousel',
            itemWidth: block.itemWidth,
            scrollController: horizontalScrollController,
            trailingItem: trailingItem,
            onTap: (index) => block.items[index].action == null
                ? null
                : () => onAction(block.items[index].action!),
          ),
        ],
      );
    }
    if (block.layout == 'carousel') {
      // Reuse the existing row renderer so shared Catalog styling and card
      // interactions remain identical for legacy and unified product sections.
      return ProductCarouselBlockWidget(
        scrollController: horizontalScrollController,
        trailingItem: trailingItem,
        onAction: onAction,
        block: ProductCarouselBlock(
          id: block.id, enabled: block.enabled, presentation: block.presentation,
          title: block.title, subtitle: block.subtitle, items: block.items,
          showViewAll: false, viewAllLabel: block.viewAllLabel,
          viewAllAction: block.viewAllAction, cardStyle: block.cardStyle,
          itemWidth: block.itemWidth, imageRatio: block.imageRatio,
          cardRadius: block.cardRadius, showName: block.showName,
          showPrice: block.showPrice, showRegularPrice: block.showRegularPrice,
          showBadge: block.showBadge, showRating: block.showRating,
          quickAddEnabled: block.quickAddEnabled,
          contentBottomPadding: block.contentBottomPadding,
          imageSwipeEnabled: block.imageSwipeEnabled,
          quickAddAppearance: block.quickAddAppearance,
          wishlistAppearance: block.wishlistAppearance,
          cardOutlineColor: block.cardOutlineColor,
          cardOutlineWidth: block.cardOutlineWidth,
        ),
      );
    }
    final shared = ref.watch(sharedProductCardProvider);
    if (shared != null) {
      return SharedHomeProductCollection(
        items: block.items,
        settings: CmsPageComponent(
          id: shared.id,
          type: shared.type,
          enabled: shared.enabled,
          settings: {
            ...shared.settings,
            'show_name': block.showName,
            'show_price': block.showPrice,
            'show_regular_price': block.showRegularPrice,
            'show_rating': block.showRating,
            'show_badge': block.showBadge,
          },
        ),
        onAction: onAction,
        title: block.title,
        subtitle: block.subtitle,
        showViewAll: false,
        viewAllAction: block.viewAllAction,
        viewAllLabel: block.viewAllLabel,
        columns: block.columns,
        trailingItem: trailingItem,
      );
    }
    final int columns = block.columns.clamp(1, 4).toInt();

    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: !block.showName && !block.showRating ? 8 : 10,
      ),
      child: Column(
        children: [
          if (block.title != null)
            HomeBlockTitle(
              title: block.title ?? '',
              showAction: false,
              actionLabel:
                  block.viewAllLabel ??
                  (Localizations.localeOf(context).languageCode == 'ar'
                      ? 'عرض الكل'
                      : 'View all'),
              onPressed: block.viewAllAction == null
                  ? null
                  : () {
                      onAction(block.viewAllAction!);
                    },
            ),
          if (block.subtitle != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(
                block.subtitle!,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                const double spacing = 12;
                final double itemWidth =
                    (constraints.maxWidth - ((columns - 1) * spacing)) /
                    columns;
                final double itemHeight =
                    (itemWidth / block.imageRatio) +
                    _homeProductContentHeight(
                      context,
                      items: block.items,
                      showName: block.showName,
                      showPrice: block.showPrice,
                      showRegularPrice: block.showRegularPrice,
                      showRating: block.showRating,
                      contentBottomPadding: block.contentBottomPadding,
                    );

                return GridView.builder(
                  itemCount: block.items.length + (trailingItem == null ? 0 : 1),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: spacing,
                    mainAxisSpacing: spacing,
                    mainAxisExtent: itemHeight,
                  ),
                  itemBuilder: (BuildContext context, int index) {
                    if (index == block.items.length) return trailingItem!;
                    return _HomeProductCardAdapter(
                      product: block.items[index],
                      onAction: onAction,
                      cardStyle: block.cardStyle,
                      cardOutlineColor: block.cardOutlineColor,
                      cardOutlineWidth: block.cardOutlineWidth,
                      imageRatio: block.imageRatio,
                      cardRadius: block.cardRadius,
                      showName: block.showName,
                      showPrice: block.showPrice,
                      showRegularPrice: block.showRegularPrice,
                      showBadge: block.showBadge,
                      showRating: block.showRating,
                      quickAddEnabled: block.quickAddEnabled,
                      contentBottomPadding: block.contentBottomPadding,
                      imageSwipeEnabled: block.imageSwipeEnabled,
                      quickAddAppearance: block.quickAddAppearance,
                      wishlistAppearance: block.wishlistAppearance,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class BundleCollectionBlockWidget extends StatelessWidget {
  const BundleCollectionBlockWidget({
    required this.block,
    required this.onAction,
    super.key,
  });

  final BundleCollectionBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) {
    final Widget heading = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (block.title != null)
          HomeBlockTitle(
            title: block.title!,
            showAction: false,
            actionLabel: '',
            onPressed: null,
          ),
        if (block.subtitle != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text(
              block.subtitle!,
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
    if (block.items.isEmpty) {
      return heading;
    }

    final Widget content;
    if (block.layout == 'grid') {
      final int columns = block.columns.clamp(1, 3).toInt();
      content = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: block.items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: 245,
          ),
          itemBuilder: (BuildContext context, int index) => _BundleCard(
            item: block.items[index],
            block: block,
            onAction: onAction,
          ),
        ),
      );
    } else {
      content = SizedBox(
        height: block.layout == 'banner' ? 190 : 245,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          scrollDirection: Axis.horizontal,
          itemCount: block.items.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (BuildContext context, int index) => SizedBox(
            width: block.layout == 'banner'
                ? MediaQuery.sizeOf(context).width - 48
                : 220,
            child: _BundleCard(
              item: block.items[index],
              block: block,
              onAction: onAction,
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(children: <Widget>[heading, content]),
    );
  }
}

class _BundleCard extends StatelessWidget {
  const _BundleCard({
    required this.item,
    required this.block,
    required this.onAction,
  });

  final HomeBundleItem item;
  final BundleCollectionBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) {
    final Color primary = Theme.of(context).colorScheme.primary;
    final view = Material(
      color: Theme.of(context).colorScheme.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(block.cardRadius),
        side: BorderSide(color: primary.withValues(alpha: 0.18)),
      ),
      child: InkWell(
        onTap: () => onAction(item.action),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (block.showImage)
                Expanded(
                  child: item.imageUrl == null
                      ? DecoratedBox(
                          decoration: BoxDecoration(
                            color: primary.withValues(alpha: 0.09),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.inventory_2_outlined,
                            color: primary,
                            size: 42,
                          ),
                        )
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: AppNetworkImage(
                            decodeAtDisplaySize: true,
                            imageUrl: item.imageUrl!,
                            fit: BoxFit.cover,
                            semanticLabel: item.name,
                          ),
                        ),
                ),
              if (block.showImage) const SizedBox(height: 10),
              Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
              ),
              if (item.description.isNotEmpty)
                Text(
                  item.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  if (block.showDiscount && item.discountValue > 0)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        child: Text(
                          item.pricing == 'percentage'
                              ? '${item.discountValue.toStringAsFixed(0)}% خصم'
                              : 'وفر ${item.discountValue.toStringAsFixed(0)}',
                          style: TextStyle(
                            color: primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  const Spacer(),
                  Text(
                    item.ctaLabel,
                    style: TextStyle(
                      color: primary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.arrow_back, color: primary, size: 18),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return _editableHomeRow(block, block.items, item, view);
  }
}

class SectionHeaderBlockWidget extends StatelessWidget {
  const SectionHeaderBlockWidget({
    required this.block,
    required this.onAction,
    super.key,
  });

  final SectionHeaderBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  block.title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (block.subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    block.subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (block.actionLabel != null && block.action != null)
            TextButton(
              onPressed: () {
                onAction(block.action!);
              },
              child: Text(block.actionLabel!),
            ),
        ],
      ),
    );
  }
}

class BrandCarouselBlockWidget extends StatelessWidget {
  const BrandCarouselBlockWidget({
    required this.block,
    required this.onAction,
    super.key,
  });

  final BrandCarouselBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (block.title != null)
            HomeBlockTitle(
              title: block.title!,
              showAction: false,
              actionLabel: '',
              onPressed: null,
            ),
          if (block.subtitle != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(block.subtitle!),
            ),
          if (block.layout == 'grid')
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: block.items.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: block.columns,
                  crossAxisSpacing: block.gap,
                  mainAxisSpacing: block.gap,
                  childAspectRatio: block.showNames ? 0.82 : 1,
                ),
                itemBuilder: (_, int index) => _BrandTile(
                  item: block.items[index],
                  block: block,
                  onAction: onAction,
                ),
              ),
            )
          else
            SizedBox(
              height: block.itemWidth + (block.showNames ? 42 : 16),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                scrollDirection: Axis.horizontal,
                itemCount: block.items.length,
                separatorBuilder: (_, _) => SizedBox(width: block.gap),
                itemBuilder: (BuildContext context, int index) {
                  return SizedBox(
                    width: block.itemWidth,
                    child: _BrandTile(
                      item: block.items[index],
                      block: block,
                      onAction: onAction,
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _BrandTile extends StatelessWidget {
  const _BrandTile({
    required this.item,
    required this.block,
    required this.onAction,
  });

  final BrandItem item;
  final BrandCarouselBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  Widget build(BuildContext context) {
    final BorderRadius radius = switch (block.imageShape) {
      'circle' => BorderRadius.circular(999),
      'square' => BorderRadius.zero,
      _ => BorderRadius.circular(18),
    };
    final view = Column(
      children: <Widget>[
        Expanded(
          child: Semantics(
            button: item.action != null,
            label: item.name,
            child: Material(
              color: Theme.of(context).colorScheme.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: radius,
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: item.action == null
                    ? null
                    : () => onAction(item.action!),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: AppNetworkImage(
                    decodeAtDisplaySize: true,
                    imageUrl: item.logoUrl,
                    fit: BoxFit.contain,
                    semanticLabel: item.name,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (block.showNames) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ],
    );
    return _editableHomeRow(block, block.items, item, view);
  }
}

class PromoStripBlockWidget extends StatefulWidget {
  const PromoStripBlockWidget({
    required this.block,
    required this.onAction,
    super.key,
  });

  final PromoStripBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  State<PromoStripBlockWidget> createState() => _PromoStripBlockWidgetState();
}

class _PromoStripBlockWidgetState extends State<PromoStripBlockWidget> {
  Timer? _timer;
  int _messageIndex = 0;

  List<String> get _messages {
    if (widget.block.enableTransition && widget.block.messages.isNotEmpty) {
      return widget.block.messages;
    }
    return <String>[widget.block.text];
  }

  @override
  void initState() {
    super.initState();
    _configureTimer();
  }

  @override
  void didUpdateWidget(covariant PromoStripBlockWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.block.messages != widget.block.messages ||
        oldWidget.block.enableTransition != widget.block.enableTransition ||
        oldWidget.block.changeEverySeconds != widget.block.changeEverySeconds) {
      _messageIndex = 0;
      _configureTimer();
    }
  }

  void _configureTimer() {
    _timer?.cancel();
    if (_messages.length < 2) {
      return;
    }
    _timer = Timer.periodic(
      Duration(seconds: widget.block.changeEverySeconds),
      (_) {
        if (mounted) {
          setState(
            () => _messageIndex = (_messageIndex + 1) % _messages.length,
          );
        }
      },
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final PromoStripBlock block = widget.block;
    final HomeAction? action = block.action;
    final Color backgroundColor = _parseHexColor(
      block.backgroundColor,
      fallback: Theme.of(context).colorScheme.primary,
    );
    final Color textColor = _parseHexColor(
      block.textColor,
      fallback: Theme.of(context).colorScheme.onPrimary,
    );

    Widget content = Semantics(
      button: action != null,
      label: block.text,
      child: ExcludeSemantics(
        child: Material(
          color: backgroundColor,
          child: InkWell(
            onTap: action == null
                ? null
                : () {
                    widget.onAction(action);
                  },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Center(
                child: AnimatedSwitcher(
                  duration: Duration(
                    milliseconds: block.transitionDurationMilliseconds,
                  ),
                  transitionBuilder:
                      (Widget child, Animation<double> animation) =>
                          switch (block.transitionEffect) {
                            'slide_up' => SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, .45),
                                end: Offset.zero,
                              ).animate(animation),
                              child: FadeTransition(
                                opacity: animation,
                                child: child,
                              ),
                            ),
                            'slide_left' => SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(.45, 0),
                                end: Offset.zero,
                              ).animate(animation),
                              child: FadeTransition(
                                opacity: animation,
                                child: child,
                              ),
                            ),
                            'scale' => ScaleTransition(
                              scale: animation,
                              child: FadeTransition(
                                opacity: animation,
                                child: child,
                              ),
                            ),
                            _ => FadeTransition(
                              opacity: animation,
                              child: child,
                            ),
                          },
                  child: Text(
                    _messages[_messageIndex],
                    key: ValueKey<int>(_messageIndex),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: textColor,
                      fontWeight: FontWeight.w800,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (block.height != null) {
      content = SizedBox(height: block.height, child: content);
    }
    if (block.width != null) {
      content = FractionallySizedBox(
        widthFactor: block.width! / 100,
        child: content,
      );
    }
    return content;
  }
}

class CouponBannerBlockWidget extends StatelessWidget {
  const CouponBannerBlockWidget({
    required this.block,
    this.onAction,
    super.key,
  });

  final CouponBannerBlock block;
  final ValueChanged<HomeAction>? onAction;

  @override
  Widget build(BuildContext context) {
    if (block.title == null &&
        block.description == null &&
        block.couponCode == null &&
        block.imageUrl == null) {
      return const SizedBox.shrink();
    }

    final ThemeData theme = Theme.of(context);
    final ColorScheme colorScheme = theme.colorScheme;
    final bool hasImage = block.imageUrl != null;
    final Color foregroundColor = _parseHexColor(
      block.textColor,
      fallback: hasImage ? Colors.white : colorScheme.onSecondaryContainer,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Semantics(
        container: true,
        label: block.title ?? 'كوبون خصم',
        child: Material(
          color: _parseHexColor(
            block.backgroundColor,
            fallback: colorScheme.secondaryContainer,
          ),
          borderRadius: BorderRadius.circular(block.borderRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: block.action == null || onAction == null
                ? null
                : () => onAction!(block.action!),
            child: Stack(
              children: [
                if (hasImage) ...[
                  Positioned.fill(
                    child: AppNetworkImage(
                      decodeAtDisplaySize: true,
                      imageUrl: block.imageUrl!,
                      fit: BoxFit.cover,
                      semanticLabel: block.title,
                    ),
                  ),
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerRight,
                          end: Alignment.centerLeft,
                          colors: [Color(0xD9000000), Color(0x8A000000)],
                        ),
                      ),
                    ),
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (block.title != null)
                        Text(
                          block.title!,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: foregroundColor,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      if (block.description != null) ...[
                        if (block.title != null) const SizedBox(height: 6),
                        Text(
                          block.description!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: foregroundColor,
                            height: 1.5,
                          ),
                        ),
                      ],
                      if (block.couponCode != null) ...[
                        if (block.title != null || block.description != null)
                          const SizedBox(height: 14),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Semantics(
                            button: true,
                            label: 'نسخ كود الخصم ${block.couponCode}',
                            child: FilledButton.tonalIcon(
                              onPressed: () async {
                                await _copyCouponCode(
                                  context,
                                  block.couponCode!,
                                );
                              },
                              icon: const Icon(Icons.copy_rounded),
                              label: Text(block.couponCode!),
                              style: FilledButton.styleFrom(
                                backgroundColor: _parseHexColor(
                                  block.accentColor,
                                  fallback: colorScheme.primary,
                                ),
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _copyCouponCode(BuildContext context, String couponCode) async {
    await Clipboard.setData(ClipboardData(text: couponCode));

    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(const SnackBar(content: Text('تم نسخ كود الخصم')));
  }
}

class CountdownBlockWidget extends StatefulWidget {
  const CountdownBlockWidget({required this.block, this.onAction, super.key});

  final CountdownBlock block;
  final ValueChanged<HomeAction>? onAction;

  @override
  State<CountdownBlockWidget> createState() {
    return _CountdownBlockWidgetState();
  }
}

class _CountdownBlockWidgetState extends State<CountdownBlockWidget> {
  Timer? _timer;
  Duration _remaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    _configureTimer();
  }

  @override
  void didUpdateWidget(covariant CountdownBlockWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.block.endsAt != widget.block.endsAt) {
      _configureTimer();
    }
  }

  void _configureTimer() {
    _timer?.cancel();
    _remaining = _calculateRemaining();

    if (_remaining == Duration.zero) {
      return;
    }

    _timer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      final Duration nextRemaining = _calculateRemaining();

      if (nextRemaining == _remaining) {
        return;
      }

      setState(() {
        _remaining = nextRemaining;
      });

      if (nextRemaining == Duration.zero) {
        timer.cancel();
      }
    });
  }

  Duration _calculateRemaining() {
    final DateTime? endsAt = widget.block.endsAt;

    if (endsAt == null) {
      return Duration.zero;
    }

    final Duration difference = endsAt.difference(DateTime.now().toUtc());

    return difference.isNegative ? Duration.zero : difference;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colorScheme = theme.colorScheme;
    final bool expired = _remaining == Duration.zero;

    if (expired) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Semantics(
          liveRegion: true,
          label: widget.block.expiredText,
          child: Text(
            widget.block.expiredText,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    final int days = _remaining.inDays;
    final int hours = widget.block.showDays
        ? _remaining.inHours.remainder(24)
        : _remaining.inHours;
    final int minutes = _remaining.inMinutes.remainder(60);
    final int seconds = _remaining.inSeconds.remainder(60);
    final String semanticsLabel = [
      if (widget.block.title != null) widget.block.title!,
      if (widget.block.showDays) '$days يوم',
      if (widget.block.showHours) '$hours ساعة',
      if (widget.block.showMinutes) '$minutes دقيقة',
      if (widget.block.showSeconds) '$seconds ثانية',
    ].join('، ');

    final Color textColor = _parseHexColor(
      widget.block.textColor,
      fallback: colorScheme.onSurface,
    );
    final Color boxColor = _parseHexColor(
      widget.block.boxColor,
      fallback: colorScheme.surfaceContainerHigh,
    );

    return Semantics(
      container: true,
      label: semanticsLabel,
      child: ExcludeSemantics(
        child: Material(
          color: _parseHexColor(
            widget.block.backgroundColor,
            fallback: colorScheme.surface,
          ),
          child: InkWell(
            onTap: widget.block.action == null || widget.onAction == null
                ? null
                : () => widget.onAction!(widget.block.action!),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Column(
                children: [
                  if (widget.block.title != null) ...[
                    Text(
                      widget.block.title!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: textColor,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: _countdownUnits(
                      days,
                      hours,
                      minutes,
                      seconds,
                      boxColor,
                      textColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _countdownUnits(
    int days,
    int hours,
    int minutes,
    int seconds,
    Color boxColor,
    Color textColor,
  ) {
    final List<_CountdownUnit> units = <_CountdownUnit>[
      if (widget.block.showDays)
        _CountdownUnit(
          value: days,
          label: 'يوم',
          boxColor: boxColor,
          textColor: textColor,
          layoutStyle: widget.block.layoutStyle,
        ),
      if (widget.block.showHours)
        _CountdownUnit(
          value: hours,
          label: 'ساعة',
          boxColor: boxColor,
          textColor: textColor,
          layoutStyle: widget.block.layoutStyle,
        ),
      if (widget.block.showMinutes)
        _CountdownUnit(
          value: minutes,
          label: 'دقيقة',
          boxColor: boxColor,
          textColor: textColor,
          layoutStyle: widget.block.layoutStyle,
        ),
      if (widget.block.showSeconds)
        _CountdownUnit(
          value: seconds,
          label: 'ثانية',
          boxColor: boxColor,
          textColor: textColor,
          layoutStyle: widget.block.layoutStyle,
        ),
    ];
    final List<Widget> children = <Widget>[];
    for (int i = 0; i < units.length; i++) {
      if (i > 0) children.add(const SizedBox(width: 8));
      children.add(units[i]);
    }
    return children;
  }
}

class _CountdownUnit extends StatelessWidget {
  const _CountdownUnit({
    required this.value,
    required this.label,
    required this.boxColor,
    required this.textColor,
    required this.layoutStyle,
  });

  final int value;
  final String label;
  final Color boxColor;
  final Color textColor;
  final String layoutStyle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String formattedValue = value.toString().padLeft(2, '0');

    final bool minimal = layoutStyle == 'minimal_inline';
    final bool split = layoutStyle == 'split_labels';
    final bool circle = layoutStyle == 'circles';
    final bool flip = layoutStyle == 'flip_clock';
    final Widget valueText = Text(
      formattedValue,
      maxLines: 1,
      style: theme.textTheme.titleLarge?.copyWith(
        color: textColor,
        fontWeight: FontWeight.w900,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return Expanded(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: minimal || split ? Colors.transparent : boxColor,
          shape: circle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: circle ? null : BorderRadius.circular(flip ? 6 : 14),
          border: minimal
              ? Border.all(color: textColor.withValues(alpha: .25))
              : null,
          gradient: flip
              ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    boxColor.withValues(alpha: .75),
                    boxColor,
                    boxColor.withValues(alpha: .8),
                  ],
                )
              : null,
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 6,
            vertical: circle ? 14 : 10,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              valueText,
              SizedBox(height: split ? 7 : 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: textColor.withValues(alpha: 0.72),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class VideoBannerBlockWidget extends StatefulWidget {
  const VideoBannerBlockWidget({
    required this.block,
    required this.onAction,
    super.key,
  });

  final VideoBannerBlock block;
  final ValueChanged<HomeAction> onAction;

  @override
  State<VideoBannerBlockWidget> createState() => _VideoBannerBlockWidgetState();
}

class _VideoBannerBlockWidgetState extends State<VideoBannerBlockWidget> {
  VideoPlayerController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _configureController();
  }

  @override
  void didUpdateWidget(covariant VideoBannerBlockWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.block.videoUrl != widget.block.videoUrl) {
      _configureController();
      return;
    }
    if (oldWidget.block.loop != widget.block.loop ||
        oldWidget.block.muted != widget.block.muted) {
      _applyPlaybackSettings();
    }
  }

  Future<void> _configureController() async {
    final VideoPlayerController? oldController = _controller;
    final VideoPlayerController controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.block.videoUrl),
    );
    _controller = controller;
    _failed = false;
    await oldController?.dispose();
    try {
      await controller.initialize();
      await _applyPlaybackSettings();
      if (widget.block.autoPlay) {
        await controller.play();
      }
      if (mounted && identical(_controller, controller)) {
        setState(() {});
      }
    } catch (_) {
      if (mounted && identical(_controller, controller)) {
        setState(() => _failed = true);
      }
    }
  }

  Future<void> _applyPlaybackSettings() async {
    final VideoPlayerController? controller = _controller;
    if (controller == null) {
      return;
    }
    await controller.setLooping(widget.block.loop);
    await controller.setVolume(widget.block.muted ? 0 : 1);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _togglePlayback() {
    final VideoPlayerController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }
    if (controller.value.isPlaying) {
      controller.pause();
    } else {
      controller.play();
    }
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final VideoPlayerController? controller = _controller;
    final bool ready =
        !_failed && controller != null && controller.value.isInitialized;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Semantics(
        button: true,
        label: 'فيديو ترويجي',
        hint: 'اضغط للتشغيل أو الإيقاف',
        child: ExcludeSemantics(
          child: AspectRatio(
            aspectRatio: widget.block.aspectRatio,
            child: Material(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _togglePlayback,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (widget.block.posterUrl != null)
                      AppNetworkImage(
                        decodeAtDisplaySize: true,
                        imageUrl: widget.block.posterUrl!,
                        fit: BoxFit.cover,
                        semanticLabel: 'صورة معاينة الفيديو',
                      )
                    else
                      ColoredBox(
                        color: colorScheme.surfaceContainerHighest,
                        child: Icon(
                          Icons.movie_outlined,
                          size: 56,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if (ready) VideoPlayer(controller),
                    if (!ready || !controller.value.isPlaying)
                      const DecoratedBox(
                        decoration: BoxDecoration(color: Color(0x26000000)),
                      ),
                    if (!ready || !controller.value.isPlaying)
                      Center(
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            color: Color(0xE6FFFFFF),
                            shape: BoxShape.circle,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Icon(
                              Icons.play_arrow_rounded,
                              size: 36,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                    if (widget.block.action != null)
                      PositionedDirectional(
                        end: 10,
                        bottom: 10,
                        child: FilledButton.tonalIcon(
                          onPressed: () =>
                              widget.onAction(widget.block.action!),
                          icon: const Icon(Icons.arrow_forward_rounded),
                          label: const Text('عرض التفاصيل'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TextBlockWidget extends StatelessWidget {
  const TextBlockWidget({required this.block, super.key});

  final TextBlock block;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextAlign textAlign = switch (block.alignment) {
      HomeTextAlignment.left => TextAlign.left,
      HomeTextAlignment.center => TextAlign.center,
      HomeTextAlignment.right => TextAlign.right,
    };
    final Color textColor = _parseHexColor(
      block.textColor,
      fallback: theme.colorScheme.onSurface,
    );
    final Color backgroundColor = _parseHexColor(
      block.backgroundColor,
      fallback: Colors.transparent,
    );
    final FontWeight fontWeight = switch (block.fontWeight) {
      'bold' => FontWeight.w700,
      'medium' => FontWeight.w500,
      _ => FontWeight.w400,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (block.title != null)
                  Text(
                    block.title!,
                    textAlign: textAlign,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: textColor,
                      fontSize: block.titleSize,
                      fontWeight: fontWeight == FontWeight.w400
                          ? FontWeight.w900
                          : fontWeight,
                    ),
                  ),
                if (block.title != null && block.content != null)
                  const SizedBox(height: 8),
                if (block.content != null)
                  Text(
                    block.content!,
                    textAlign: textAlign,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: textColor,
                      fontSize: block.contentSize,
                      fontWeight: fontWeight,
                      height: 1.6,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DividerBlockWidget extends StatelessWidget {
  const DividerBlockWidget({required this.block, super.key});

  final DividerBlock block;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: block.margin),
        child: SizedBox(
          height: block.thickness,
          child: ColoredBox(
            color: _parseHexColor(
              block.color,
              fallback: Theme.of(context).dividerColor,
            ),
          ),
        ),
      ),
    );
  }
}

Color _parseHexColor(String? value, {required Color fallback}) {
  if (value == null) {
    return fallback;
  }

  String normalized = value.trim().replaceFirst('#', '');

  if (normalized.length == 3) {
    normalized = normalized
        .split('')
        .map((String character) => '$character$character')
        .join();
  }

  if (normalized.length == 6) {
    normalized = 'ff$normalized';
  }

  if (normalized.length != 8) {
    return fallback;
  }

  final int? colorValue = int.tryParse(normalized, radix: 16);

  return colorValue == null ? fallback : Color(colorValue);
}

double _homeProductContentHeight(
  BuildContext context, {
  required List<HomeProductItem> items,
  required bool showName,
  required bool showPrice,
  required bool showRegularPrice,
  required bool showRating,
  required double contentBottomPadding,
  bool compact = false,
}) {
  // Keep the established rich-card layout; price-only collections should not
  // reserve the same name/rating area when those fields are intentionally off.
  if (showName || showRating) return 126;
  if (!showPrice) return 0;
  return items.fold<double>(0, (height, item) {
    final itemHeight = ProductCard.priceOnlyContentHeight(
      context,
      price: item.price,
      regularPrice: showRegularPrice ? item.regularPrice : null,
      currencySymbol: item.currencySymbol,
      compact: compact,
      contentBottomPadding: contentBottomPadding,
    );
    return itemHeight > height ? itemHeight : height;
  });
}

class _HomeProductCardAdapter extends StatelessWidget {
  const _HomeProductCardAdapter({
    required this.product,
    required this.onAction,
    this.compact = false,
    this.cardStyle = 'outlined',
    this.cardOutlineColor,
    this.cardOutlineWidth = 1,
    this.imageRatio = 1,
    this.cardRadius = 20,
    this.showName = true,
    this.showPrice = true,
    this.showRegularPrice = true,
    this.showBadge = true,
    this.showRating = false,
    this.quickAddEnabled = true,
    this.contentBottomPadding = 12,
    this.imageSwipeEnabled = false,
    this.quickAddAppearance,
    this.wishlistAppearance = const ProductWishlistAppearance(),
  });

  final HomeProductItem product;
  final ValueChanged<HomeAction> onAction;
  final bool compact;
  final String cardStyle;
  final String? cardOutlineColor;
  final double cardOutlineWidth;
  final double imageRatio;
  final double cardRadius;
  final bool showName;
  final bool showPrice;
  final bool showRegularPrice;
  final bool showBadge;
  final bool showRating;
  final bool quickAddEnabled;
  final double contentBottomPadding;
  final bool imageSwipeEnabled;
  final ProductQuickAddAppearance? quickAddAppearance;
  final ProductWishlistAppearance wishlistAppearance;

  @override
  Widget build(BuildContext context) {
    final HomeAction? action = product.action;

    return ProductCard(
      name: product.name,
      imageUrl: product.imageUrl,
      imageUrls: product.imageUrls,
      imageSwipeEnabled: imageSwipeEnabled,
      price: product.price,
      regularPrice: product.regularPrice,
      currencySymbol: product.currencySymbol,
      inStock: product.inStock,
      badgeLabel: product.badge,
      badgeType: _resolveBadgeType(product),
      compact: compact,
      imageAspectRatio: imageRatio,
      cardRadius: cardRadius,
      showBorder: cardStyle == 'outlined',
      outlineWidth: cardOutlineWidth,
      outlineColor: _parseHexColor(
        cardOutlineColor,
        fallback: Theme.of(context).colorScheme.primary,
      ),
      elevation: cardStyle == 'elevated' ? 3 : 0,
      showName: showName,
      showPrice: showPrice,
      showRegularPrice: showRegularPrice,
      showBadge: showBadge,
      showRating: showRating,
      rating: product.rating,
      reviewCount: product.reviewCount,
      quickAddProductId: quickAddEnabled ? product.id : null,
      quickAddAppearance: quickAddAppearance,
      contentBottomPadding: contentBottomPadding,
      wishlistProductId: product.id,
      wishlistAppearance: wishlistAppearance,
      onTap: action == null
          ? null
          : () {
              onAction(action);
            },
    );
  }

  ProductBadgeType _resolveBadgeType(HomeProductItem product) {
    if (!product.inStock) {
      return ProductBadgeType.outOfStock;
    }

    final String badge = product.badge?.trim().toLowerCase() ?? '';

    if (badge.contains('جديد') || badge.contains('new')) {
      return ProductBadgeType.newArrival;
    }

    if (badge.contains('عرض') ||
        badge.contains('خصم') ||
        badge.contains('offer') ||
        badge.contains('sale')) {
      return ProductBadgeType.offer;
    }

    return ProductBadgeType.custom;
  }
}

class HomeBlockTitle extends StatelessWidget {
  const HomeBlockTitle({
    required this.title,
    required this.showAction,
    required this.actionLabel,
    required this.onPressed,
    super.key,
  });

  final String title;
  final bool showAction;
  final String actionLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
            ),
          ),
          if (showAction && onPressed != null)
            TextButton(onPressed: onPressed, child: Text(actionLabel)),
        ],
      ),
    );
  }
}
