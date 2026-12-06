import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobishop_store_app/shared/widgets/common/carousel_arrow_layout.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';

/// Navigation reuses the row's controller without resizing its artwork slots.
class QuickLinksCarousel extends StatefulWidget {
  const QuickLinksCarousel({
    required this.block,
    required this.height,
    required this.itemWidth,
    required this.gap,
    required this.itemBuilder,
    this.contentPadding = 0,
    super.key,
  });

  final QuickLinksBlock block;
  final double height;
  final double itemWidth;
  final double gap;
  final double contentPadding;
  final IndexedWidgetBuilder itemBuilder;

  @override
  State<QuickLinksCarousel> createState() => _QuickLinksCarouselState();
}

class _QuickLinksCarouselState extends State<QuickLinksCarousel>
    with WidgetsBindingObserver {
  final ScrollController _controller = ScrollController();
  final Set<int> _pointers = <int>{};
  Timer? _timer;
  bool _hovering = false;
  bool _scrolling = false;
  bool _foreground = true;
  int _page = 0;
  int? _visibleColumns;
  bool _atStart = true;
  bool _atEnd = false;

  int get _pages =>
      (widget.block.items.length / (_visibleColumns ?? widget.block.columns))
          .ceil();
  double get _step =>
      (widget.itemWidth + widget.gap) *
      (_visibleColumns ?? widget.block.columns);
  bool get _overflow => widget.block.items.length > widget.block.columns;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_updatePage);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _schedule();
  }

  @override
  void didUpdateWidget(covariant QuickLinksCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _page = _page.clamp(0, (_pages - 1).clamp(0, _pages));
    _schedule();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updatePage();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _schedule();
  }

  void _updatePage() {
    if (!_controller.hasClients || !_controller.position.hasContentDimensions) {
      return;
    }
    final outsideSides =
        widget.block.showArrows &&
        widget.block.arrowPlacement == 'outside' &&
        widget.block.arrowPosition == 'sides';
    final visibleColumns = outsideSides
        ? ((_controller.position.viewportDimension + widget.gap) /
                  (widget.itemWidth + widget.gap))
              .floor()
              .clamp(1, widget.block.columns)
        : widget.block.columns;
    final columnsChanged = visibleColumns != _visibleColumns;
    _visibleColumns = visibleColumns;
    final max = _controller.position.maxScrollExtent;
    final page = max > 0 && _controller.offset >= max - 1
        ? _pages - 1
        : (_controller.offset / _step).round();
    final bounded = page.clamp(0, (_pages - 1).clamp(0, _pages));
    final atStart = _controller.offset <= 1;
    final atEnd = _controller.offset >= max - 1;
    if (columnsChanged ||
        bounded != _page ||
        atStart != _atStart ||
        atEnd != _atEnd) {
      setState(() {
        _page = bounded;
        _atStart = atStart;
        _atEnd = atEnd;
      });
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (!mounted ||
        !_foreground ||
        !_overflow ||
        !widget.block.autoPlay ||
        _pointers.isNotEmpty ||
        _hovering ||
        _scrolling ||
        MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      return;
    }
    _timer = Timer(
      Duration(milliseconds: widget.block.intervalMilliseconds),
      () {
        if (!mounted) return;
        final box = context.findRenderObject();
        final visible =
            box is RenderBox &&
            box.hasSize &&
            (box.localToGlobal(Offset.zero) & box.size).overlaps(
              Offset.zero & MediaQuery.sizeOf(context),
            );
        if (visible && (ModalRoute.of(context)?.isCurrent ?? true)) {
          _move(1);
        } else {
          _schedule();
        }
      },
    );
  }

  void _move(int direction) {
    if (!_controller.hasClients || !_overflow) return;
    final max = _controller.position.maxScrollExtent;
    final offset = _controller.offset;
    double target;
    if (direction > 0 && offset >= max - 1) {
      if (!widget.block.loop) return;
      target = 0;
    } else if (direction < 0 && offset <= 1) {
      if (!widget.block.loop) return;
      target = max;
    } else {
      target = (offset + direction * _step).clamp(0, max);
    }
    _goTo(target);
  }

  void _goTo(double offset) {
    _timer?.cancel();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpTo(offset);
      _schedule();
    } else {
      _controller
          .animateTo(
            offset,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeInOut,
          )
          .whenComplete(() {
            if (mounted) _schedule();
          });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  Color _color(String value) {
    final hex = value.substring(1);
    final normalized = hex.length == 3
        ? hex.split('').map((c) => '$c$c').join()
        : hex;
    return Color(int.parse(normalized, radix: 16) | 0xFF000000);
  }

  Widget _arrow(int direction, String label) {
    final enabled = widget.block.loop || (direction < 0 ? !_atStart : !_atEnd);
    final style = widget.block.arrowStyle;
    final background = style == 'plain'
        ? Colors.transparent
        : _color(widget.block.arrowBackground);
    return IconButton(
      key: ValueKey(
        direction < 0 ? 'quick-links-previous' : 'quick-links-next',
      ),
      tooltip: label,
      onPressed: enabled ? () => _move(direction) : null,
      iconSize: widget.block.arrowSize,
      color: _color(widget.block.arrowColor),
      style: IconButton.styleFrom(
        backgroundColor: background,
        minimumSize: const Size(48, 48),
        shape: style == 'circle'
            ? const CircleBorder()
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  style == 'rounded' ? 12 : 0,
                ),
              ),
      ),
      icon: Icon(direction < 0 ? Icons.chevron_left : Icons.chevron_right),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final previous = rtl ? 'السابق' : 'Previous';
    final next = rtl ? 'التالي' : 'Next';
    final showArrows = _overflow && widget.block.showArrows;
    final position = widget.block.arrowPosition;
    final viewport = Padding(
      padding: EdgeInsets.symmetric(horizontal: widget.contentPadding),
      child: SizedBox(
        height: widget.height,
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification.depth != 0) return false;
            if (notification is ScrollStartNotification) {
              _scrolling = true;
              _schedule();
            } else if (notification is ScrollEndNotification) {
              _scrolling = false;
              _updatePage();
              _schedule();
            }
            return false;
          },
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (_) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _updatePage();
              });
              return false;
            },
            child: ListView.separated(
              controller: _controller,
              padding: EdgeInsets.zero,
              scrollDirection: Axis.horizontal,
              itemCount: widget.block.items.length,
              separatorBuilder: (_, _) => SizedBox(width: widget.gap),
              itemBuilder: widget.itemBuilder,
            ),
          ),
        ),
      ),
    );
    return MouseRegion(
      onEnter: (_) {
        _hovering = true;
        _schedule();
      },
      onExit: (_) {
        _hovering = false;
        _schedule();
      },
      child: Listener(
        onPointerDown: (event) {
          _pointers.add(event.pointer);
          _schedule();
        },
        onPointerUp: (event) {
          _pointers.remove(event.pointer);
          _schedule();
        },
        onPointerCancel: (event) {
          _pointers.remove(event.pointer);
          _schedule();
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (showArrows)
              CarouselArrowLayout(
                position: position,
                placement: widget.block.arrowPlacement,
                previous: _arrow(-1, previous),
                next: _arrow(1, next),
                child: viewport,
              )
            else
              viewport,
            if (_overflow && widget.block.showDots)
              Wrap(
                alignment: WrapAlignment.center,
                children: List.generate(
                  _pages,
                  (index) => Semantics(
                    selected: index == _page,
                    label: rtl
                        ? 'مجموعة ${index + 1} من $_pages'
                        : 'Group ${index + 1} of $_pages',
                    child: IconButton(
                      key: ValueKey('quick-links-page-$index'),
                      onPressed: () => _goTo(
                        (index * _step).clamp(
                          0,
                          _controller.position.maxScrollExtent,
                        ),
                      ),
                      iconSize: index == _page ? 10 : 7,
                      color: _color(
                        widget.block.arrowColor,
                      ).withValues(alpha: index == _page ? 1 : .35),
                      icon: const Icon(Icons.circle),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
