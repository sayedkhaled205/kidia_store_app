import 'package:mobishop_store_app/features/page_builder/presentation/widgets/preview_edit_region.dart';
import 'package:mobishop_store_app/features/cart/presentation/widgets/cart_count_pulse.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/features/search/presentation/catalog_search_launcher.dart';
import 'package:mobishop_store_app/features/search/presentation/voice_search_dialog.dart';
import 'package:flutter/material.dart';
import 'package:mobishop_store_app/core/app_design/application_identity_provider58.dart';
import 'package:mobishop_store_app/core/theme/builder_font_family.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/features/cart/presentation/providers/cart_state_providers.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_footer_label.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';

List<Map<String, dynamic>> _configuredHeaderRows(
  CmsPageComponent header, {
  String key = 'layout_json',
}) {
  final dynamic raw = header.json(key)['rows'];
  if (raw is! List) return const <Map<String, dynamic>>[];
  return raw
      .whereType<Map>()
      .map((Map<dynamic, dynamic> row) => Map<String, dynamic>.from(row))
      .toList(growable: false);
}

double _regularHeaderHeight(CmsPageComponent header) {
  final int count = _configuredHeaderRows(header).length;
  if (count <= 1) {
    return header.number('height', 64).clamp(48, 120).toDouble();
  }
  final double first = header
      .number('row_1_height', 48)
      .clamp(24, 100)
      .toDouble();
  final double remaining = header
      .number('row_2_height', 48)
      .clamp(24, 100)
      .toDouble();
  final double gap =
      (header.number('row_gap', 8).clamp(0, 24) -
              header.number('row_merge', 0).clamp(0, 24))
          .clamp(0, 24)
          .toDouble();
  final double padding =
      header.number('vertical_padding', 8).clamp(0, 24).toDouble() * 2;
  return (padding + first + (remaining * (count - 1)) + (gap * (count - 1)))
      .clamp(48, 360)
      .toDouble();
}

double _compactHeaderHeight(CmsPageComponent header) {
  final double configured = header
      .number('compact_height', 60)
      .clamp(44, 100)
      .toDouble();
  final int count = _configuredHeaderRows(
    header,
    key: 'compact_layout_json',
  ).length;
  if (count <= 1) {
    return configured;
  }
  final double first = header
      .number('row_1_height', 48)
      .clamp(24, 100)
      .toDouble();
  final double remaining = header
      .number('row_2_height', 48)
      .clamp(24, 100)
      .toDouble();
  final double gap =
      (header.number('row_gap', 8).clamp(0, 24) -
              header.number('row_merge', 0).clamp(0, 24))
          .clamp(0, 24)
          .toDouble();
  final double padding =
      header.number('vertical_padding', 8).clamp(0, 24).toDouble() * 2;
  final double rowsHeight =
      padding + first + (remaining * (count - 1)) + (gap * (count - 1));
  return rowsHeight.clamp(configured, 360).toDouble();
}

typedef CmsPageLayoutWidgetBuilder =
    Widget Function(BuildContext context, CmsPageLayout layout);

/// Selector keys stay compatible with saved layouts; named choices resolve to
/// actual bundled assets rather than platform-dependent generic family names.
String? cmsPageFontFamily(String configuredFont) =>
    builderFontFamily(configuredFont);

/// The page owns its outer inset. Component insets are additional only when
/// present in the component's saved settings; no inherited/default inset is
/// added a second time.
double cmsContentHorizontalPadding(
  CmsPageLayout layout, {
  CmsPageComponent? component,
  String componentKey = 'outer_horizontal_padding',
}) {
  final double pagePadding = layout
      .number('content_horizontal_padding', 20)
      .clamp(0, 40)
      .toDouble();
  final double elementPadding =
      component != null && component.settings.containsKey(componentKey)
      ? component.number(componentKey, 0).clamp(0, 40).toDouble()
      : 0;
  return pagePadding + elementPadding;
}

class CmsElementFrame extends StatelessWidget {
  const CmsElementFrame({
    required this.component,
    required this.child,
    super.key,
  });

  final CmsPageComponent component;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final String raw = component.string('background_color', '#FFFFFF').trim();
    final Color background = _color(raw, Colors.white);
    final double mergeUp = component
        .number('margin_top', 0)
        .clamp(0, 80)
        .toDouble();
    final double mergeDown = component
        .number('margin_bottom', 0)
        .clamp(0, 80)
        .toDouble();
    return PreviewEditRegion(target: component.id, child: Transform.translate(
      offset: Offset(0, mergeDown - mergeUp),
      child: Material(
        color: background,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: component
                .number('padding_horizontal', 0)
                .clamp(0, 40)
                .toDouble(),
            vertical: component
                .number('padding_vertical', 0)
                .clamp(0, 40)
                .toDouble(),
          ),
          child: Padding(
            padding: EdgeInsets.only(
              top: component.number('space_up', 0).clamp(0, 80).toDouble(),
              bottom: component.number('space_down', 0).clamp(0, 80).toDouble(),
            ),
            child: child,
          ),
        ),
      ),
    ));
  }
}

class CmsPageLayoutLoader extends ConsumerWidget {
  const CmsPageLayoutLoader({
    required this.page,
    required this.builder,
    super.key,
  });

  final String page;
  final CmsPageLayoutWidgetBuilder builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<CmsPageLayout> state = ref.watch(
      cmsPageLayoutProvider(page),
    );
    final CmsPageLayout? resolved = state.value;
    if (resolved != null) {
      return builder(context, resolved);
    }
    if (state.hasError) {
      return builder(context, CmsPageLayout.fallback(page));
    }
    return const Scaffold(
      body: SafeArea(child: Center(child: CircularProgressIndicator())),
    );
  }
}

class CmsPageHeaderAction {
  const CmsPageHeaderAction({
    required this.type,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.key,
    this.color,
  });

  final String type;
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Key? key;
  final Color? color;
}

class CmsPageScaffold extends StatefulWidget {
  const CmsPageScaffold({
    required this.layout,
    required this.defaultTitle,
    required this.body,
    super.key,
    this.actions = const <CmsPageHeaderAction>[],
    this.bottomNavigationBar,
    this.backgroundColor,
    this.scrollController,
  });

  final CmsPageLayout layout;
  final String defaultTitle;
  final Widget body;
  final List<CmsPageHeaderAction> actions;
  final Widget? bottomNavigationBar;
  final Color? backgroundColor;
  final ScrollController? scrollController;

  @override
  State<CmsPageScaffold> createState() => _CmsPageScaffoldState();
}

class _CmsPageScaffoldState extends State<CmsPageScaffold> {
  static const double _collapseThreshold = 32;
  static const double _expandThreshold = 8;

  bool _collapsed = false;
  double _collapseProgress = 0;

  @override
  void initState() {
    super.initState();
    widget.scrollController?.addListener(_handleControllerScroll);
  }

  void _handleControllerScroll() {
    final ScrollController? controller = widget.scrollController;
    if (controller == null || !controller.hasClients) return;
    _updateCollapsed(controller.position.extentBefore);
  }

  void _updateCollapsed(double extentBefore) {
    final bool enabled = widget.layout.header.boolean(
      'collapse_on_scroll',
      false,
    );
    final bool next =
        enabled &&
        (_collapsed
            ? extentBefore > _expandThreshold
            : extentBefore > _collapseThreshold);
    final bool scrollLinked =
        widget.layout.header.string('collapse_transition', 'smooth_compact') ==
        'smooth_compact';
    final double collapseDistance = switch (widget.layout.header.string(
      'collapse_speed',
      'medium',
    )) {
      'fast' => 44,
      'slow' => 96,
      _ => 64,
    };
    final double nextProgress = enabled
        ? (extentBefore / collapseDistance).clamp(0, 1).toDouble()
        : 0;
    if (next != _collapsed ||
        (scrollLinked && (nextProgress - _collapseProgress).abs() > .001)) {
      setState(() {
        _collapsed = next;
        _collapseProgress = scrollLinked ? nextProgress : (next ? 1 : 0);
      });
    }
  }

  bool _handleScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final ScrollController? controller = widget.scrollController;
    if (controller != null && controller.hasClients) {
      _updateCollapsed(controller.position.extentBefore);
    } else {
      _updateCollapsed(notification.metrics.extentBefore);
    }
    return false;
  }

  @override
  void didUpdateWidget(covariant CmsPageScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController?.removeListener(_handleControllerScroll);
      widget.scrollController?.addListener(_handleControllerScroll);
    }
    if (oldWidget.layout.page != widget.layout.page ||
        !widget.layout.header.boolean('collapse_on_scroll', false)) {
      _collapsed = false;
      _collapseProgress = 0;
    }
  }

  @override
  void dispose() {
    widget.scrollController?.removeListener(_handleControllerScroll);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String configuredFont = widget.layout.string('font_family', 'system');
    final String? fontFamily = cmsPageFontFamily(configuredFont);
    final ThemeData pageTheme = fontFamily == null
        ? Theme.of(context)
        : Theme.of(context).copyWith(
            textTheme: Theme.of(context).textTheme.apply(
              fontFamily: fontFamily,
              fontFamilyFallback: const <String>['Noto Sans Arabic'],
            ),
            primaryTextTheme: Theme.of(context).primaryTextTheme.apply(
              fontFamily: fontFamily,
              fontFamilyFallback: const <String>['Noto Sans Arabic'],
            ),
          );
    final bool collapsed =
        widget.layout.header.boolean('collapse_on_scroll', false) && _collapsed;
    final String transition = widget.layout.header.string(
      'collapse_transition',
      'smooth_compact',
    );
    final double compactHeight = _compactHeaderHeight(widget.layout.header);
    final double compactContentHeight =
        widget.layout.header.number('search_height', 40).clamp(32, 64) +
        (widget.layout.header.number('vertical_padding', 8).clamp(0, 24) * 2);
    final bool needsCompactSearchRoom = transition == 'smooth_compact';
    final double regularHeight = _regularHeaderHeight(widget.layout.header);
    final double resolvedCompactHeight =
        needsCompactSearchRoom && compactHeight < compactContentHeight
        ? compactContentHeight
        : compactHeight;
    final double targetHeight = transition == 'smooth_compact'
        ? regularHeight +
              ((resolvedCompactHeight - regularHeight) * _collapseProgress)
        : (collapsed ? resolvedCompactHeight : regularHeight);
    final Duration duration = transition == 'instant'
        ? Duration.zero
        : switch (widget.layout.header.string('collapse_speed', 'medium')) {
            'fast' => const Duration(milliseconds: 160),
            'slow' => const Duration(milliseconds: 420),
            _ => const Duration(milliseconds: 260),
          };
    return PreviewEditScope(page: widget.layout.page, child: Theme(
      data: pageTheme,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: targetHeight),
        duration: transition == 'smooth_compact' ? Duration.zero : duration,
        curve: Curves.easeOutCubic,
        builder: (BuildContext context, double animatedHeight, Widget? child) =>
            Scaffold(
              backgroundColor:
                  widget.backgroundColor ??
                  _color(
                    widget.layout.string(
                      'page_background_color',
                      widget.layout.string('background_color', ''),
                    ),
                    widget.layout.page == 'home'
                        ? Colors.white
                        : Theme.of(context).scaffoldBackgroundColor,
                  ),
              appBar: CmsPageAppBar(
                layout: widget.layout,
                defaultTitle: widget.defaultTitle,
                actions: widget.actions,
                compact: collapsed,
                collapseProgress: transition == 'smooth_compact'
                    ? _collapseProgress
                    : (collapsed ? 1 : 0),
                visibleHeight: animatedHeight,
              ),
              body: NotificationListener<ScrollNotification>(
                onNotification: _handleScroll,
                child: widget.body,
              ),
              bottomNavigationBar: widget.bottomNavigationBar == null ? null : PreviewEditRegion(page: widget.layout.page, target: 'footer', child: widget.bottomNavigationBar!),
            ),
      ),
    ));
  }
}

class CmsPageAppBar extends StatelessWidget implements PreferredSizeWidget {
  const CmsPageAppBar({
    required this.layout,
    required this.defaultTitle,
    super.key,
    this.actions = const <CmsPageHeaderAction>[],
    this.compact = false,
    this.collapseProgress,
    this.visibleHeight,
  });

  final CmsPageLayout layout;
  final String defaultTitle;
  final List<CmsPageHeaderAction> actions;
  final bool compact;
  final double? collapseProgress;
  final double? visibleHeight;

  CmsPageComponent get _header => layout.header;

  @override
  Size get preferredSize => Size.fromHeight(
    _header.enabled
        ? _visibleHeight +
              _header.number('margin_top', 0).clamp(0, 80) +
              _header.number('margin_bottom', 0).clamp(0, 80) +
              _header.number('space_up', 0).clamp(0, 80) +
              _header.number('space_down', 0).clamp(0, 80)
        : 0,
  );

  double get _visibleHeight {
    if (visibleHeight != null) return visibleHeight!;
    if (!compact) return _regularHeaderHeight(_header);
    final double configured = _compactHeaderHeight(_header);
    if (_header.string('collapse_transition', 'smooth_compact') !=
        'smooth_compact') {
      return configured;
    }
    final double required =
        _header.number('search_height', 40).clamp(32, 64) +
        (_header.number('vertical_padding', 8).clamp(0, 24) * 2);
    return configured < required ? required : configured;
  }

  @override
  Widget build(BuildContext context) {
    if (!_header.enabled) return const SizedBox.shrink();
    final String compactStyle = _header.string('compact_style', 'standard');
    final String transition = _header.string(
      'collapse_transition',
      'smooth_compact',
    );
    final Duration transitionDuration = _transitionDuration(transition);
    final Color configuredRegularBackground = _color(
      _header.string('background_color', '#FFFFFF'),
      Theme.of(context).colorScheme.surface,
    );
    final Color regularBackground =
        _header.string('style', 'standard') == 'transparent'
        ? configuredRegularBackground.withValues(alpha: 0)
        : configuredRegularBackground;
    final Color compactBackground = compactStyle == 'transparent'
        ? Colors.transparent
        : _color(
            _header.string('compact_background_color', '#FFFFFF'),
            Theme.of(context).colorScheme.surface,
          );
    final Color foreground = _color(
      _header.string('icon_color', '#1F2933'),
      Theme.of(context).colorScheme.onSurface,
    );
    final List<Map<String, dynamic>> rows = compact
        ? _compactLayoutRows()
        : _layoutRows();
    final double progress = (collapseProgress ?? (compact ? 1 : 0))
        .clamp(0, 1)
        .toDouble();
    final double regularPadding = _header
        .number('horizontal_padding', 16)
        .clamp(0, 32);
    final double compactPadding = _header
        .number('compact_horizontal_padding', 16)
        .clamp(0, 32);
    final double padding = _lerp(regularPadding, compactPadding, progress);
    final double configuredSideMargin = _header
        .number(
          'compact_side_margin',
          compactStyle == 'floating' || compactStyle == 'pill' ? 8 : 0,
        )
        .clamp(0, 32);
    final double sideMargin = _lerp(0, configuredSideMargin, progress);
    final double regularRadius = _header.number('corner_radius', 0);
    final double compactRadius = _header
        .number(
          'compact_radius',
          compactStyle == 'pill'
              ? 40
              : compactStyle == 'floating'
              ? 16
              : 0,
        )
        .clamp(0, 40);
    // The editor serializes zero even when no custom radius was chosen.
    // Let the pill preset shape itself; retain explicit positive overrides.
    final double shapedCompactRadius =
        compactStyle == 'pill' && compactRadius == 0
        ? _compactHeaderHeight(_header) / 2
        : compactRadius;
    final double radius = _lerp(regularRadius, shapedCompactRadius, progress);
    final String regularShadow = _header.string('shadow', 'subtle');
    final String compactShadow = _header.string(
      'compact_shadow',
      compactStyle == 'transparent' ? 'none' : 'subtle',
    );
    final double elevation = _lerp(
      _shadowElevation(regularShadow),
      _shadowElevation(compactShadow),
      progress,
    );
    final Color background = transition == 'smooth_compact'
        ? Color.lerp(regularBackground, compactBackground, progress)!
        : (compact ? compactBackground : regularBackground);
    final Color regularBorder = _color(
      _header.string('border_color', '#E2E6E4'),
      Colors.transparent,
    );
    final Color compactBorder = _color(
      _header.string('compact_border_color', '#E2E6E4'),
      Colors.transparent,
    );
    final Color borderColor = transition == 'smooth_compact'
        ? Color.lerp(regularBorder, compactBorder, progress)!
        : (compact ? compactBorder : regularBorder);
    final double borderWidth = _lerp(
      _header.number('border_width', 0),
      _header.number('compact_border_width', 0),
      progress,
    );
    return PreviewEditRegion(page: layout.page, target: 'header', child: Padding(
      padding: EdgeInsets.fromLTRB(
        sideMargin,
        _header.number('margin_top', 0).clamp(0, 80) +
            _header.number('space_up', 0).clamp(0, 80),
        sideMargin,
        _header.number('margin_bottom', 0).clamp(0, 80) +
            _header.number('space_down', 0).clamp(0, 80),
      ),
      child: Material(
        color: background,
        elevation: elevation,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: borderWidth <= 0
              ? BorderSide.none
              : BorderSide(color: borderColor, width: borderWidth),
        ),
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: _visibleHeight,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: padding,
                vertical: _header.number('vertical_padding', 8).clamp(0, 24),
              ),
              child: transition == 'smooth_compact'
                  ? _smoothCompactContent(
                      context,
                      color: foreground,
                      actionRightOffset: regularPadding - padding - sideMargin,
                      width:
                          MediaQuery.sizeOf(context).width -
                          (sideMargin * 2) -
                          (padding * 2),
                      progress: progress,
                    )
                  : AnimatedSwitcher(
                      key: const Key('cms-page-app-bar-transition'),
                      duration: transitionDuration,
                      reverseDuration: transitionDuration,
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder:
                          (Widget child, Animation<double> animation) =>
                              _transitionBuilder(transition, child, animation),
                      child: FittedBox(
                        key: ValueKey<bool>(compact),
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.center,
                        child: SizedBox(
                          width:
                              (MediaQuery.sizeOf(context).width -
                                      (sideMargin * 2) -
                                      (padding * 2))
                                  .clamp(1, double.infinity)
                                  .toDouble(),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: rows.indexed
                                .expand((entry) sync* {
                                  if (entry.$1 > 0) {
                                    yield SizedBox(
                                      height:
                                          (_header
                                                      .number('row_gap', 8)
                                                      .clamp(0, 24) -
                                                  _header
                                                      .number('row_merge', 0)
                                                      .clamp(0, 24))
                                              .clamp(0, 24)
                                              .toDouble(),
                                    );
                                  }
                                  yield _positionedHeaderRow(
                                    entry.$1,
                                    rows.length,
                                    _headerRow(context, entry.$2, foreground),
                                  );
                                })
                                .toList(growable: false),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    ));
  }

  double _lerp(num start, num end, double progress) =>
      start.toDouble() + ((end.toDouble() - start.toDouble()) * progress);

  Widget _positionedHeaderRow(int index, int rowCount, Widget child) {
    final bool single = rowCount <= 1;
    final double height = single
        ? (_visibleHeight -
                  (_header.number('vertical_padding', 8).clamp(0, 24) * 2))
              .clamp(0, double.infinity)
              .toDouble()
        : _header
              .number(index == 0 ? 'row_1_height' : 'row_2_height', 48)
              .clamp(24, 100)
              .toDouble();
    final String position = _header.string(
      single
          ? 'header_position'
          : index == 0
          ? 'row_1_position'
          : 'row_2_position',
      'center',
    );
    final Alignment alignment = switch (position) {
      'up' => Alignment.topCenter,
      'down' => Alignment.bottomCenter,
      _ => Alignment.center,
    };
    return SizedBox(
      height: height,
      child: Align(alignment: alignment, child: child),
    );
  }

  double _shadowElevation(String shadow) => switch (shadow) {
    'none' => 0,
    'strong' => 6,
    _ => 2,
  };

  Widget _smoothCompactContent(
    BuildContext context, {
    required Color color,
    required double actionRightOffset,
    required double width,
    required double progress,
  }) {
    final List<Map<String, dynamic>> regularRows = _layoutRows();
    final List<Map<String, dynamic>> compactRows = _compactLayoutRows();
    final Set<String> regularItems = _rowItems(regularRows);
    final Set<String> compactItems = _rowItems(compactRows);
    final bool aligned = _header.boolean('align_compact_cart', false);
    final String primaryItem =
        aligned &&
            regularItems.contains('title') &&
            compactItems.contains('title')
        ? 'title'
        : 'search_bar';
    final bool morphSearch =
        regularItems.contains(primaryItem) &&
        compactItems.contains(primaryItem);
    if (!morphSearch) {
      return Stack(
        key: const Key('cms-page-app-bar-scroll-transition'),
        alignment: Alignment.center,
        children: <Widget>[
          _scrollLinkedContent(
            context,
            rows: regularRows,
            color: color,
            width: width,
            opacity: 1 - progress,
            translateY: -24 * progress,
          ),
          _scrollLinkedContent(
            context,
            rows: compactRows,
            color: color,
            width: width,
            opacity: progress,
            translateY: 14 * (1 - progress),
          ),
        ],
      );
    }

    const Set<String> fixedActionItems = <String>{
      'cart',
      'orders',
      'wishlist',
      'account',
    };
    final Set<String> persistentActions = regularItems
        .where(fixedActionItems.contains)
        .toSet();
    final Set<String> removed = <String>{primaryItem, ...persistentActions};
    final List<Map<String, dynamic>> fadingRegular = _rowsWithoutItems(
      regularRows,
      removed,
      preserveEmptyRows: true,
    );
    final List<Map<String, dynamic>> fadingCompact = _rowsWithoutItems(
      compactRows,
      removed,
    );
    final double compactSearchFraction =
        _header
            .number('compact_search_width_percent', 84)
            .clamp(30, 100)
            .toDouble() /
        100;
    final double regularSearchFraction = _itemWidthFraction(
      regularRows,
      primaryItem,
      fallback: 1,
    );
    final double searchFraction = _lerp(
      regularSearchFraction,
      compactSearchFraction,
      progress,
    );
    final double searchHeight = _header
        .number('search_height', 40)
        .clamp(32, 64)
        .toDouble();
    final double regularContentHeight =
        (_regularHeaderHeight(_header) -
                (_header.number('vertical_padding', 8).clamp(0, 24) * 2))
            .clamp(searchHeight, double.infinity)
            .toDouble();

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // Android can send zero width while attaching or resizing the view.
        // The next layout will provide the actual space for the search bar.
        if (constraints.maxWidth < 1 || constraints.maxHeight <= 0) {
          return const SizedBox.shrink();
        }
        final double availableWidth = width
            .clamp(1, constraints.maxWidth)
            .toDouble();
        final double startTop = aligned && regularRows.length == 1
            ? (regularContentHeight - searchHeight) / 2
            : _itemTopInRows(
                regularRows,
                primaryItem,
              ).clamp(0, regularContentHeight - searchHeight).toDouble();
        final double endTop = ((constraints.maxHeight - searchHeight) / 2)
            .clamp(0, double.infinity)
            .toDouble();
        final double regularActionTop = aligned
            ? ((_header.boolean('collapse_on_scroll', false)
                          ? _compactHeaderHeight(_header)
                          : _regularHeaderHeight(_header)) -
                      _header.number('vertical_padding', 8).clamp(0, 24) * 2 -
                      48) /
                  2
            : persistentActions.isEmpty
            ? 0
            : persistentActions
                  .map((String item) => _itemTopInRows(regularRows, item))
                  .reduce(
                    (double current, double next) =>
                        current < next ? current : next,
                  )
                  .clamp(2, double.infinity)
                  .toDouble();
        return Stack(
          key: const Key('cms-page-app-bar-scroll-transition'),
          clipBehavior: Clip.none,
          children: <Widget>[
            if (fadingRegular.isNotEmpty)
              Positioned.fill(
                child: _scrollLinkedContent(
                  context,
                  rows: fadingRegular,
                  color: color,
                  width: availableWidth,
                  opacity: 1 - progress,
                  translateY: -8 * progress,
                  alignment: Alignment.topCenter,
                ),
              ),
            if (fadingCompact.isNotEmpty)
              Positioned.fill(
                child: _scrollLinkedContent(
                  context,
                  rows: fadingCompact,
                  color: color,
                  width: availableWidth,
                  opacity: progress,
                  translateY: 8 * (1 - progress),
                ),
              ),
            Positioned(
              top: _lerp(startTop, endTop, progress),
              left: 0,
              width: availableWidth * searchFraction,
              height: searchHeight,
              child: KeyedSubtree(
                key: const Key('cms-page-morphing-search'),
                child: _positionedItem(
                  primaryItem,
                  primaryItem == 'title'
                      ? Center(child: _rawItem(context, 'title', color))
                      : _searchBar(
                          context,
                          _resolvedAction(context, 'search'),
                          color,
                        ),
                ),
              ),
            ),
            if (persistentActions.isNotEmpty)
              Positioned(
                // Keep actions at their expanded viewport position while the
                // search and header shrink, including changing side insets.
                top: regularActionTop,
                right: actionRightOffset,
                height: 48,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: persistentActions
                      .map(
                        (String item) => Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal:
                                _header.number('icon_gap', 6).clamp(0, 24) / 2,
                          ),
                          child: _item(context, item, color),
                        ),
                      )
                      .toList(growable: false),
                ),
              ),
          ],
        );
      },
    );
  }

  Set<String> _rowItems(List<Map<String, dynamic>> rows) =>
      rows.expand(_columns).expand((Map<String, dynamic> column) {
        final dynamic raw = column['items'];
        return raw is List ? raw.map((dynamic item) => '$item') : <String>[];
      }).toSet();

  List<Map<String, dynamic>> _rowsWithoutItems(
    List<Map<String, dynamic>> rows,
    Set<String> removed, {
    bool preserveEmptyRows = false,
  }) {
    return rows
        .map((Map<String, dynamic> row) {
          final List<Map<String, dynamic>> columns = _columns(row)
              .map((Map<String, dynamic> column) {
                final dynamic raw = column['items'];
                final List<String> items = raw is List
                    ? raw
                          .map((dynamic item) => '$item')
                          .where((String item) => !removed.contains(item))
                          .toList(growable: false)
                    : <String>[];
                return <String, dynamic>{...column, 'items': items};
              })
              .toList(growable: false);
          return <String, dynamic>{...row, 'columns': columns};
        })
        .where(
          (Map<String, dynamic> row) =>
              _columns(row).any(
                (Map<String, dynamic> column) =>
                    (column['items'] as List?)?.isNotEmpty ?? false,
              ) ||
              preserveEmptyRows,
        )
        .toList(growable: false);
  }

  double _itemWidthFraction(
    List<Map<String, dynamic>> rows,
    String item, {
    required double fallback,
  }) {
    for (final Map<String, dynamic> row in rows) {
      for (final Map<String, dynamic> column in _columns(row)) {
        final dynamic raw = column['items'];
        if (raw is List &&
            raw.map((dynamic value) => '$value').contains(item)) {
          return (((column['width'] as num?)?.toDouble() ?? 100) / 100)
              .clamp(.1, 1)
              .toDouble();
        }
      }
    }
    return fallback;
  }

  double _itemTopInRows(List<Map<String, dynamic>> rows, String item) {
    double top = 0;
    final double gap =
        (_header.number('row_gap', 8).clamp(0, 24) -
                _header.number('row_merge', 0).clamp(0, 24))
            .clamp(0, 24)
            .toDouble();
    for (final MapEntry<int, Map<String, dynamic>> entry
        in rows.asMap().entries) {
      final Map<String, dynamic> row = entry.value;
      final Set<String> items = _columns(row).expand((
        Map<String, dynamic> column,
      ) {
        final dynamic raw = column['items'];
        return raw is List
            ? raw.map((dynamic value) => '$value')
            : const <String>[];
      }).toSet();
      final double contentHeight = _rowContentHeight(items);
      final bool single = rows.length <= 1;
      final double rowHeight = single
          ? (_regularHeaderHeight(_header) -
                    (_header.number('vertical_padding', 8).clamp(0, 24) * 2))
                .clamp(0, double.infinity)
                .toDouble()
          : _header
                .number(entry.key == 0 ? 'row_1_height' : 'row_2_height', 48)
                .clamp(24, 100)
                .toDouble();
      final String position = _header.string(
        single
            ? 'header_position'
            : entry.key == 0
            ? 'row_1_position'
            : 'row_2_position',
        'center',
      );
      final double inside = position == 'down'
          ? (rowHeight - contentHeight).clamp(0, double.infinity).toDouble()
          : position == 'center'
          ? ((rowHeight - contentHeight) / 2)
                .clamp(0, double.infinity)
                .toDouble()
          : 0;
      if (items.contains(item)) return top + inside;
      top += rowHeight + gap;
    }
    return top;
  }

  double _rowContentHeight(Set<String> items) {
    if (items.isEmpty) return 0;
    return items
        .map((String item) {
          if (item == 'search_bar') {
            return _header.number('search_height', 40).clamp(32, 64).toDouble();
          }
          if (item == 'logo') {
            final double subtitle = _header.string('subtitle', '').isEmpty
                ? 0
                : 11;
            return _header.number('logo_height', 38).clamp(20, 80).toDouble() +
                subtitle;
          }
          if (item == 'title') {
            return (_header.number('title_font_size', 18).clamp(10, 42) *
                    _header.number('title_line_height', 1.2).clamp(.8, 2))
                .toDouble();
          }
          final String prefix = item == 'search' ? 'search_icon' : item;
          return _header
              .number('${prefix}_size', _header.number('icon_size', 24))
              .clamp(14, 40)
              .toDouble();
        })
        .reduce(
          (double current, double next) => current > next ? current : next,
        );
  }

  Widget _scrollLinkedContent(
    BuildContext context, {
    required List<Map<String, dynamic>> rows,
    required Color color,
    required double width,
    required double opacity,
    required double translateY,
    Alignment alignment = Alignment.center,
  }) {
    if (opacity <= .001) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      ignoring: opacity < .5,
      child: Opacity(
        opacity: opacity.clamp(0, 1).toDouble(),
        child: Transform.translate(
          offset: Offset(0, translateY),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: alignment,
            child: SizedBox(
              width: width.clamp(1, double.infinity).toDouble(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: rows.indexed
                    .expand((entry) sync* {
                      if (entry.$1 > 0) {
                        yield SizedBox(
                          height:
                              (_header.number('row_gap', 8).clamp(0, 24) -
                                      _header
                                          .number('row_merge', 0)
                                          .clamp(0, 24))
                                  .clamp(0, 24)
                                  .toDouble(),
                        );
                      }
                      yield _positionedHeaderRow(
                        entry.$1,
                        rows.length,
                        _headerRow(context, entry.$2, color),
                      );
                    })
                    .toList(growable: false),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Duration _transitionDuration(String transition) {
    if (transition == 'instant') return Duration.zero;
    return switch (_header.string('collapse_speed', 'medium')) {
      'fast' => const Duration(milliseconds: 160),
      'slow' => const Duration(milliseconds: 420),
      _ => const Duration(milliseconds: 260),
    };
  }

  Widget _transitionBuilder(
    String transition,
    Widget child,
    Animation<double> animation,
  ) {
    if (transition == 'instant') return child;
    final Animation<double> curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final bool compactChild = child.key == const ValueKey<bool>(true);
    final Animation<Offset> slide = Tween<Offset>(
      begin: transition == 'smooth_compact'
          ? Offset(0, compactChild ? 0.28 : -0.28)
          : const Offset(0, -0.22),
      end: Offset.zero,
    ).animate(curved);
    return switch (transition) {
      'fade' => FadeTransition(opacity: curved, child: child),
      'slide' => SlideTransition(position: slide, child: child),
      'scale' => FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
          alignment: Alignment.topCenter,
          child: child,
        ),
      ),
      _ => FadeTransition(
        opacity: curved,
        child: SlideTransition(position: slide, child: child),
      ),
    };
  }

  Widget _headerRow(
    BuildContext context,
    Map<String, dynamic> row,
    Color color,
  ) {
    final List<Map<String, dynamic>> columns = _columns(row);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        children: columns
            .map((column) {
              final double width =
                  (column['width'] as num?)?.toDouble() ??
                  (100 / columns.length);
              final String align = '${column['align'] ?? 'center'}';
              return Expanded(
                flex: (width * 100).round().clamp(1, 10000).toInt(),
                child: _slot(
                  context,
                  column['items'],
                  align == 'left'
                      ? Alignment.centerLeft
                      : align == 'right'
                      ? Alignment.centerRight
                      : Alignment.center,
                  color,
                ),
              );
            })
            .toList(growable: false),
      ),
    );
  }

  List<Map<String, dynamic>> _columns(Map<String, dynamic> row) {
    final dynamic rawColumns = row['columns'];
    if (rawColumns is List) {
      final List<Map<String, dynamic>> columns = rawColumns
          .whereType<Map>()
          .map((column) => Map<String, dynamic>.from(column))
          .take(6)
          .toList(growable: false);
      if (columns.isNotEmpty) return columns;
    }
    // Backward compatibility for layouts saved before the percentage-column schema.
    return <Map<String, dynamic>>[
      <String, dynamic>{
        'width': 33.33,
        'align': 'left',
        'items': row['left'] ?? <String>[],
      },
      <String, dynamic>{
        'width': 33.34,
        'align': 'center',
        'items': row['center'] ?? <String>[],
      },
      <String, dynamic>{
        'width': 33.33,
        'align': 'right',
        'items': row['right'] ?? <String>[],
      },
    ];
  }

  List<Map<String, dynamic>> _layoutRows() {
    final dynamic raw = _header.json('layout_json')['rows'];
    if (raw is List) {
      final rows = raw
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .take(3)
          .toList();
      if (rows.isNotEmpty) return rows;
    }
    if (layout.page == 'product') {
      return <Map<String, dynamic>>[
        <String, dynamic>{
          'left': <String>['back'],
          'center': <String>['title'],
          'right': <String>['cart', 'wishlist'],
        },
      ];
    }
    return <Map<String, dynamic>>[
      <String, dynamic>{
        'left': <String>[],
        'center': <String>['title'],
        'right': <String>['search', 'cart'],
      },
    ];
  }

  List<Map<String, dynamic>> _compactLayoutRows() {
    final dynamic raw = _header.json('compact_layout_json')['rows'];
    if (raw is List) {
      final rows = raw
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .take(3)
          .toList();
      if (rows.isNotEmpty) return rows;
    }
    return <Map<String, dynamic>>[
      <String, dynamic>{
        'columns': <Map<String, dynamic>>[
          <String, dynamic>{
            'width': 84,
            'align': 'left',
            'items': <String>['search_bar'],
          },
          <String, dynamic>{
            'width': 16,
            'align': 'right',
            'items': <String>['cart'],
          },
        ],
      },
    ];
  }

  Widget _slot(
    BuildContext context,
    dynamic rawItems,
    Alignment alignment,
    Color color,
  ) {
    final List<String> items = rawItems is List
        ? rawItems
              .map((item) => '$item')
              .where((item) => item != 'subtitle')
              .toList()
        : <String>[];
    if (items.length == 1 && items.first == 'search_bar') {
      return Align(
        alignment: alignment,
        child: FractionallySizedBox(
          widthFactor:
              _header.number('search_width_percent', 100).clamp(30, 100) / 100,
          child: _positionedItem(
            'search_bar',
            _searchBar(context, _resolvedAction(context, 'search'), color),
          ),
        ),
      );
    }
    return Align(
      alignment: alignment,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: items
              .map(
                (item) => Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: _header.number('icon_gap', 6).clamp(0, 24) / 2,
                  ),
                  child: _item(context, item, color),
                ),
              )
              .toList(growable: false),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, String item, Color color) {
    return _positionedItem(item, _rawItem(context, item, color));
  }

  Widget _positionedItem(String item, Widget child) {
    final String prefix = item == 'search' ? 'search_icon' : item;
    return Transform.translate(
      offset: Offset(
        _header.number('${prefix}_offset_x', 0).clamp(-80, 80).toDouble(),
        _header.number('${prefix}_offset_y', 0).clamp(-80, 80).toDouble(),
      ),
      child: child,
    );
  }

  Widget _rawItem(BuildContext context, String item, Color color) => PreviewEditRegion(page: layout.page, target: 'header', item: item, child: _rawEditableItem(context, item, color));

  Widget _rawEditableItem(BuildContext context, String item, Color color) {
    if (item == 'title') {
      String title = cmsFooterLabel(
        _header.string('title', defaultTitle),
        defaultTitle,
        const {
              'account': ['Account', 'My account', 'حسابي'],
              'category': ['Categories', 'الأقسام', 'التصنيفات'],
              'catalog': ['Products', 'المنتجات'],
              'wishlist': ['Wishlist', 'المفضلة'],
              'product': ['Description', 'الوصف'],
            }[layout.page] ??
            const <String>[],
      );
      final String transform = _header.string('title_transform', 'none');
      if (transform == 'uppercase') {
        title = title.toUpperCase();
      } else if (transform == 'lowercase') {
        title = title.toLowerCase();
      }
      final String alignment = _header.string('title_alignment', 'center');
      final TextAlign textAlign = alignment == 'start'
          ? TextAlign.start
          : alignment == 'end'
          ? TextAlign.end
          : TextAlign.center;
      final int weight = _header.number('title_font_weight', 700).round();
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth:
              MediaQuery.sizeOf(context).width *
              _header.number('title_max_width_percent', 100).clamp(20, 100) /
              100,
        ),
        child: Text(
          title,
          key: const Key('commerce-app-bar-title'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: textAlign,
          style: TextStyle(
            color: _color(_header.string('title_color', '#1F2933'), color),
            fontSize: _header
                .number('title_font_size', 18)
                .clamp(10, 42)
                .toDouble(),
            fontWeight: FontWeight.values.firstWhere(
              (FontWeight value) => value.value == weight,
              orElse: () => FontWeight.w700,
            ),
            letterSpacing: _header
                .number('title_letter_spacing', 0)
                .clamp(-2, 8)
                .toDouble(),
            height: _header
                .number('title_line_height', 1.2)
                .clamp(.8, 2)
                .toDouble(),
          ),
        ),
      );
    }
    if (item == 'subtitle') {
      return const SizedBox.shrink(); // Legacy layouts: subtitle now belongs to the logo item.
    }
    if (item == 'logo') {
      final String url = _header.string('logo_url', '');
      final String subtitle = _header.string('subtitle', '');
      final Color logoTextColor = _color(
        _header.string('logo_text_color', '#1F2933'),
        color,
      );
      final Widget textLogo = Consumer(
        builder: (context, ref, child) {
          final identity = ref.watch(applicationIdentity58Provider);
          final storeName =
              identity?['app_name'] as String? ?? AppConfig.storeName;
          return Text(
            _header.string('logo_text', storeName),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: logoTextColor,
              fontWeight: FontWeight.w900,
              fontSize: 20,
            ),
          );
        },
      );
      final Widget logo = url.isEmpty
          ? textLogo
          : AppNetworkImage(
              imageUrl: url,
              trimTransparentPadding: true,
              contentAspectRatio: _header.number('logo_aspect_ratio', 0),
              width: _header.number('logo_width', 118),
              height: _header.number('logo_height', 38),
              fit: _header.string('logo_fit', 'contain') == 'cover'
                  ? BoxFit.cover
                  : BoxFit.contain,
              errorWidget: textLogo,
            );
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          logo,
          if (subtitle.isNotEmpty)
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: logoTextColor, fontSize: 11),
            ),
        ],
      );
    }
    final CmsPageHeaderAction? action = item == 'back'
        ? CmsPageHeaderAction(
            type: 'back',
            icon: Icons.arrow_back_rounded,
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: () => Navigator.of(context).maybePop(),
          )
        : _resolvedAction(context, item == 'search_bar' ? 'search' : item);
    if (item == 'search_bar') return _searchBar(context, action, color);
    if (action == null) return const SizedBox.shrink();
    return _actionButton(context, action, color);
  }

  Widget _searchBar(
    BuildContext context,
    CmsPageHeaderAction? action,
    Color color,
  ) => InkWell(
    onTap: action?.onPressed,
    borderRadius: BorderRadius.circular(_header.number('search_radius', 14)),
    child: Container(
      constraints: const BoxConstraints(minWidth: 120),
      height: _header.number('search_height', 40).clamp(32, 64),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: _color(
          _header.string('search_background', '#F1F3F4'),
          Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
        borderRadius: BorderRadius.circular(
          _header.number('search_radius', 14),
        ),
        border: Border.all(
          color: _color(
            _header.string('search_border_color', '#DDE3E8'),
            Colors.transparent,
          ),
          width: _header.number('search_border_width', 0),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            _iconFor(
              'search',
              _header.string('search_icon_variant', 'rounded'),
              false,
            ),
            size: _header.number('search_icon_size', 24).clamp(16, 40),
            color: _color(
              _header.string('search_icon_color', '#1F2933'),
              color,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              cmsFooterLabel(
                _header.string('search_placeholder', 'Search products'),
                Localizations.localeOf(context).languageCode == 'ar'
                    ? 'ابحث عن المنتجات'
                    : 'Search products',
                const [
                  'Search products',
                  'ابحث عن المنتجات',
                  'البحث عن المنتجات',
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: _color(
                  _header.string('search_text_color', '#5F6368'),
                  color,
                ),
                fontSize: _header
                    .number('search_font_size', 14)
                    .clamp(10, 24)
                    .toDouble(),
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
          if (_header.boolean('show_voice_search', false))
            IconButton(
              key: const Key('cms-voice-search-button'),
              tooltip: Localizations.localeOf(context).languageCode == 'ar'
                  ? 'البحث بالصوت'
                  : 'Voice search',
              onPressed: () => showVoiceCatalogSearch(context),
              icon: Icon(
                Icons.mic_none_rounded,
                size: _header.number('search_icon_size', 24).clamp(16, 40),
                color: _color(
                  _header.string('search_icon_color', '#1F2933'),
                  color,
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _actionButton(
    BuildContext context,
    CmsPageHeaderAction action,
    Color fallbackColor,
  ) {
    final String prefix = action.type == 'search'
        ? 'search_icon'
        : action.type == 'account'
        ? 'account_icon'
        : action.type;
    final String backgroundKey = action.type == 'account'
        ? 'account_background'
        : '${prefix}_background';
    final String radiusKey = action.type == 'account'
        ? 'account_radius'
        : '${prefix}_radius';
    final String style = _header.string(
      '${prefix}_style',
      action.type == 'account'
          ? _header.string('account_style', 'icon')
          : const <String>{'orders', 'support', 'menu'}.contains(action.type)
          ? 'circle'
          : 'outline',
    );
    final Color color =
        action.color ??
        _color(
          _header.string(
            '${prefix}_color',
            _header.string('icon_color', '#1F2933'),
          ),
          fallbackColor,
        );
    final Color background = _color(
      _header.string(backgroundKey, '#FFFFFF'),
      Colors.transparent,
    );
    final double size = _header
        .number('${prefix}_size', _header.number('icon_size', 24))
        .clamp(14, 40)
        .toDouble();
    final double radius = _header.number(radiusKey, 12).clamp(0, 24).toDouble();
    final bool selectedWishlist =
        action.type == 'wishlist' && action.icon == Icons.favorite_rounded;
    final String variant = _header.string('${action.type}_icon_variant', '');
    final IconData icon = action.type == 'account' && style == 'avatar'
        ? Icons.account_circle_rounded
        : AppConfig.isCmsPreview &&
              action.type != 'account' &&
              style != 'filled' &&
              !(action.type == 'wishlist' && variant.isNotEmpty) &&
              _usesApplicationIcon(action.type, variant)
        ? action.icon
        : _iconFor(action.type, variant, style == 'filled' || selectedWishlist);
    if (action.type == 'account' &&
        _header.boolean('show_account_label', false)) {
      return TextButton.icon(
        key: action.key,
        onPressed: action.onPressed,
        style: TextButton.styleFrom(
          foregroundColor: color,
          backgroundColor: style == 'filled' ? background : Colors.transparent,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
        ),
        icon: Icon(icon, size: size),
        label: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 120),
          child: Text(
            _header.string('account_label', action.tooltip),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }
    final Widget button = IconButton(
      key: action.key,
      tooltip: action.tooltip,
      onPressed: action.onPressed,
      style: IconButton.styleFrom(
        minimumSize: _header.boolean('align_compact_cart', false)
            ? const Size(48, 48)
            : null,
        backgroundColor: style == 'circle' || style == 'filled'
            ? background
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
      color: color,
      // Enlarge only the glyph. Keep button centers and tap targets fixed.
      icon: layout.page == 'account' &&
              (action.type == 'settings' || action.type == 'language')
          ? Transform.scale(
              scale: 1.32,
              child: Icon(icon, size: size),
            )
          : Icon(icon, size: size),
    );
    if (action.type != 'cart') {
      return button;
    }
    return Consumer(
      child: button,
      builder: (BuildContext context, WidgetRef ref, Widget? child) {
        final int count = ref
            .watch(cartBadgeCountProvider)
            .clamp(0, 99)
            .toInt();
        final double badgeSize = _header
            .number('cart_badge_size', 18)
            .clamp(12, 30)
            .toDouble();
        final String badgeShape = _header.string('cart_badge_shape', 'circle');
        final double badgeRadius = badgeShape == 'circle'
            ? badgeSize / 2
            : badgeShape == 'pill'
            ? badgeSize / 2
            : badgeSize * 0.28;
        return CartCountPulse(
          count: count,
          // Keep the same tappable IconButton mounted while the count loads.
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              child!,
              if (count > 0)
                Positioned.fill(
                  // The badge stays inside the button and passes taps to it.
                  child: IgnorePointer(
                    child: Align(
                      alignment: AlignmentDirectional.topEnd,
                      child: Container(
                        key: const Key('cms-cart-count-badge'),
                        constraints: BoxConstraints(
                          minWidth: badgeSize,
                          minHeight: badgeSize,
                        ),
                        width: badgeShape == 'pill' ? null : badgeSize,
                        height: badgeSize,
                        padding: EdgeInsets.symmetric(
                          horizontal: badgeShape == 'pill' ? 4 : 0,
                        ),
                        decoration: BoxDecoration(
                          color: _color(
                            _header.string('cart_badge_background', '#E94B5F'),
                            Theme.of(context).colorScheme.error,
                          ),
                          borderRadius: BorderRadius.circular(badgeRadius),
                        ),
                        // Center the count without taking the full button width.
                        child: Center(
                          widthFactor: 1,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '$count',
                              maxLines: 1,
                              style: TextStyle(
                                color: _color(
                                  _header.string(
                                    'cart_badge_text_color',
                                    '#FFFFFF',
                                  ),
                                  Theme.of(context).colorScheme.onError,
                                ),
                                fontSize: (badgeSize * 0.52)
                                    .clamp(7, 15)
                                    .toDouble(),
                                fontWeight: FontWeight.w700,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  IconData _iconFor(String type, String variant, bool filled) => switch (type) {
    'back' =>
      variant == 'chevron'
          ? Icons.chevron_left_rounded
          : variant == 'rounded'
          ? Icons.keyboard_backspace_rounded
          : Icons.arrow_back_rounded,
    'search' =>
      variant == 'classic'
          ? Icons.search
          : variant == 'minimal'
          ? Icons.manage_search_outlined
          : Icons.search_rounded,
    'cart' =>
      variant == 'cart'
          ? (filled ? Icons.shopping_cart : Icons.shopping_cart_outlined)
          : variant == 'basket'
          ? (filled ? Icons.shopping_basket : Icons.shopping_basket_outlined)
          : (filled ? Icons.shopping_bag : Icons.shopping_bag_outlined),
    'wishlist' =>
      variant == 'bookmark'
          ? (filled ? Icons.bookmark : Icons.bookmark_border)
          : variant == 'heart'
          ? (filled ? Icons.favorite : Icons.favorite_border)
          : (filled ? Icons.favorite_rounded : Icons.favorite_border_rounded),
    'account' =>
      variant == 'circle'
          ? Icons.account_circle_outlined
          : variant == 'profile'
          ? Icons.manage_accounts_outlined
          : (filled ? Icons.person : Icons.person_outline_rounded),
    'orders' =>
      variant == 'box'
          ? Icons.inventory_2_outlined
          : variant == 'list'
          ? Icons.format_list_bulleted_rounded
          : Icons.receipt_long_outlined,
    'support' =>
      variant == 'chat'
          ? Icons.chat_bubble_outline_rounded
          : variant == 'support'
          ? Icons.support_agent_rounded
          : Icons.headset_mic_outlined,
    'menu' =>
      variant == 'dots'
          ? Icons.more_horiz_rounded
          : variant == 'grid'
          ? Icons.grid_view_rounded
          : Icons.menu_rounded,
    _ => _actionFor(type)?.icon ?? Icons.circle_outlined,
  };

  bool _usesApplicationIcon(String type, String variant) {
    final String normalized = variant.trim();
    return normalized.isEmpty ||
        switch (type) {
          'back' => normalized == 'arrow',
          'search' => normalized == 'rounded',
          'cart' => normalized == 'bag',
          'wishlist' => normalized == 'heart' || normalized == 'rounded',
          'account' => normalized == 'person',
          'orders' => normalized == 'receipt',
          'support' => normalized == 'headset',
          'menu' => normalized == 'menu',
          _ => false,
        };
  }

  CmsPageHeaderAction? _resolvedAction(BuildContext context, String type) {
    final supplied = _actionFor(type);
    if (supplied != null) return supplied;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final entry = switch (type) {
      'search' => (Icons.search_rounded, arabic ? 'بحث' : 'Search', '/search'),
      'cart' => (
        Icons.shopping_bag_outlined,
        arabic ? 'السلة' : 'Cart',
        '/cart',
      ),
      'wishlist' => (
        Icons.favorite_border_rounded,
        arabic ? 'المفضلة' : 'Wishlist',
        '/wishlist',
      ),
      'account' => (
        Icons.person_outline_rounded,
        arabic ? 'حسابي' : 'Account',
        '/account',
      ),
      'orders' => (
        Icons.receipt_long_outlined,
        arabic ? 'طلباتي' : 'Orders',
        '/orders',
      ),
      'support' => (
        Icons.headset_mic_outlined,
        arabic ? 'خدمة العملاء' : 'Customer support',
        '/support',
      ),
      'menu' => (Icons.menu_rounded, arabic ? 'القائمة' : 'Menu', ''),
      _ => null,
    };
    if (entry == null) return null;
    return CmsPageHeaderAction(
      type: type,
      icon: entry.$1,
      tooltip: entry.$2,
      onPressed: () {
        if (type == 'search') {
          showCatalogSearch(context);
        } else if (type == 'menu') {
          _showNavigationMenu(context, arabic);
        } else {
          context.push(entry.$3);
        }
      },
    );
  }

  void _showNavigationMenu(BuildContext context, bool arabic) {
    final destinations = <(IconData, String, String)>[
      (Icons.home_outlined, arabic ? 'الرئيسية' : 'Home', '/'),
      (
        Icons.grid_view_rounded,
        arabic ? 'الأقسام' : 'Categories',
        '/categories',
      ),
      (Icons.shopping_bag_outlined, arabic ? 'السلة' : 'Cart', '/cart'),
      (
        Icons.favorite_border_rounded,
        arabic ? 'المفضلة' : 'Wishlist',
        '/wishlist',
      ),
      (Icons.person_outline_rounded, arabic ? 'حسابي' : 'Account', '/account'),
      (Icons.receipt_long_outlined, arabic ? 'طلباتي' : 'Orders', '/orders'),
      (
        Icons.headset_mic_outlined,
        arabic ? 'خدمة العملاء' : 'Customer support',
        '/support',
      ),
    ];
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final destination in destinations)
              ListTile(
                leading: Icon(destination.$1),
                title: Text(destination.$2),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  context.push(destination.$3);
                },
              ),
          ],
        ),
      ),
    );
  }

  CmsPageHeaderAction? _actionFor(String type) {
    for (final CmsPageHeaderAction action in actions) {
      if (action.type == type) return action;
    }
    return null;
  }
}

Color _color(String value, Color fallback) {
  final String normalized = value.replaceFirst('#', '');
  if (!RegExp(r'^[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$').hasMatch(normalized)) {
    return fallback;
  }
  final String argb = normalized.length == 6 ? 'FF$normalized' : normalized;
  return Color(int.parse(argb, radix: 16));
}
