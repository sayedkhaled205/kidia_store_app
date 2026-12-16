import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';

/// Capture the outer scroller before a recommendation grid adds its own
/// shrink-wrapped viewport. The leading row never waits for a layout check.
class CatalogPhotoViewport extends InheritedWidget {
  const CatalogPhotoViewport._(
    this.scrollable,
    this.boundedLookahead, {
    required super.child,
  });
  final ScrollableState scrollable;
  final bool boundedLookahead;

  static Widget belowFirstRow(
    BuildContext context,
    Widget child, {
    bool boundedLookahead = false,
  }) {
    if (kIsWeb ||
        AppConfig.isCmsPreview ||
        defaultTargetPlatform != TargetPlatform.android) {
      return child;
    }
    final scrollable = Scrollable.maybeOf(context, axis: Axis.vertical);
    if (scrollable == null) return child;
    return CatalogPhotoViewport._(scrollable, boundedLookahead, child: child);
  }

  @override
  bool updateShouldNotify(CatalogPhotoViewport oldWidget) =>
      scrollable != oldWidget.scrollable ||
      boundedLookahead != oldWidget.boundedLookahead;

  static Widget cover(BuildContext context, Widget image, Widget loading) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<CatalogPhotoViewport>();
    if (scope == null) return image;
    return _Cover(scope.scrollable, scope.boundedLookahead, image, loading);
  }
}

class _Cover extends StatefulWidget {
  const _Cover(
    this.scrollable,
    this.boundedLookahead,
    this.image,
    this.loading,
  );
  final ScrollableState scrollable;
  final bool boundedLookahead;
  final Widget image;
  final Widget loading;

  @override
  State<_Cover> createState() => _CoverState();
}

class _CoverState extends State<_Cover> {
  ScrollPosition? _waiting;
  ScrollNotificationObserverState? _observer;
  bool _started = false;
  bool _checkPending = false;

  void _detach() {
    _waiting?.removeListener(_onScroll);
    _waiting = null;
    _observer?.removeListener(_onMetrics);
    _observer = null;
  }

  void _start() {
    _detach();
    if (mounted && !_started) setState(() => _started = true);
  }

  void _onScroll() {
    if (!widget.boundedLookahead) return _start();
    // A shrink-wrapped grid can mount every row. Check the new scroll
    // position after layout instead of starting all downloads on one drag.
    if (_checkPending) return;
    _checkPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkPending = false;
      _check();
    });
  }

  // Scaffold relays changes in viewport or content size as an update without
  // a scroll delta. A card can become visible without moving the controller.
  void _onMetrics(ScrollNotification update) {
    if (update is ScrollUpdateNotification &&
        update.scrollDelta == null &&
        update.context == widget.scrollable.notificationContext) {
      _check();
    }
  }

  void _check() {
    if (!mounted || _started) return;
    final view = widget.scrollable;
    if (!view.mounted || !view.position.hasViewportDimension) return _start();
    final outer = view.context.findRenderObject();
    final image = context.findRenderObject();
    if (outer is! RenderBox ||
        !outer.attached ||
        !outer.hasSize ||
        image is! RenderBox ||
        !image.attached ||
        !image.hasSize ||
        outer.size.isEmpty ||
        image.size.isEmpty) {
      return _start();
    }
    final top = image.localToGlobal(Offset.zero, ancestor: outer).dy;
    if (!top.isFinite) return _start();
    final margin = widget.boundedLookahead ? image.size.height / 2 : 0;
    if (widget.boundedLookahead && top + image.size.height <= -margin) return;
    if (top < outer.size.height + margin) _start();
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_started) return widget.image;
    final position = widget.scrollable.position;
    final observer = ScrollNotificationObserver.maybeOf(context);
    // A restored offset or an in-progress scroll gets ordinary lookahead.
    if (observer == null ||
        !position.hasPixels ||
        (!widget.boundedLookahead &&
            (position.pixels != 0 || position.isScrollingNotifier.value))) {
      _started = true;
      _detach();
      return widget.image;
    }
    if (_waiting != position || _observer != observer) {
      _detach();
      _waiting = position..addListener(_onScroll);
      _observer = observer..addListener(_onMetrics);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    return widget.loading;
  }
}
