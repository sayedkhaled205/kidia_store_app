import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';

/// Capture the outer scroller before a recommendation grid adds its own
/// shrink-wrapped viewport. The leading row never waits for a layout check.
class CatalogPhotoViewport extends InheritedWidget {
  const CatalogPhotoViewport._(this.scrollable, {required super.child});
  final ScrollableState scrollable;

  static Widget belowFirstRow(BuildContext context, Widget child) {
    if (kIsWeb ||
        AppConfig.isCmsPreview ||
        defaultTargetPlatform != TargetPlatform.android) {
      return child;
    }
    final scrollable = Scrollable.maybeOf(context, axis: Axis.vertical);
    if (scrollable == null) return child;
    return CatalogPhotoViewport._(scrollable, child: child);
  }

  @override
  bool updateShouldNotify(CatalogPhotoViewport oldWidget) =>
      scrollable != oldWidget.scrollable;

  static Widget cover(BuildContext context, Widget image, Widget loading) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<CatalogPhotoViewport>();
    if (scope == null) return image;
    return _Cover(scope.scrollable, image, loading);
  }
}

class _Cover extends StatefulWidget {
  const _Cover(this.scrollable, this.image, this.loading);
  final ScrollableState scrollable;
  final Widget image;
  final Widget loading;

  @override
  State<_Cover> createState() => _CoverState();
}

class _CoverState extends State<_Cover> {
  ScrollPosition? _waiting;
  ScrollNotificationObserverState? _observer;
  bool _started = false;

  void _detach() {
    _waiting?.removeListener(_start);
    _waiting = null;
    _observer?.removeListener(_onMetrics);
    _observer = null;
  }

  void _start() {
    _detach();
    if (mounted && !_started) setState(() => _started = true);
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
    if (!top.isFinite || top < outer.size.height) _start();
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
        position.pixels != 0 ||
        position.isScrollingNotifier.value) {
      _started = true;
      _detach();
      return widget.image;
    }
    if (_waiting != position || _observer != observer) {
      _detach();
      _waiting = position..addListener(_start);
      _observer = observer..addListener(_onMetrics);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    return widget.loading;
  }
}
