import 'package:flutter/material.dart';

/// Known slot widths keep lazy estimates from stopping a page before its last card.
class CarouselItemDelegate extends SliverChildBuilderDelegate {
  CarouselItemDelegate(
    super.builder, {
    required super.childCount,
    required this.contentExtent,
    super.addAutomaticKeepAlives,
    super.semanticIndexCallback,
  });

  final double? contentExtent;

  @override
  double? estimateMaxScrollOffset(
    int firstIndex,
    int lastIndex,
    double leadingScrollOffset,
    double trailingScrollOffset,
  ) => contentExtent?.clamp(trailingScrollOffset, double.infinity).toDouble();
}

/// Uses real gutters for outside arrows so clipping parents retain hit targets.
class CarouselArrowLayout extends StatelessWidget {
  const CarouselArrowLayout({
    required this.child,
    required this.previous,
    required this.next,
    required this.position,
    this.placement,
    this.sideWidth = 32,
    this.gap,
    super.key,
  });

  final Widget child, previous, next;
  final String position;
  final String? placement;
  final double sideWidth;
  final double? gap;
  static double outsideButtonWidth(double iconSize, {double? gap}) =>
      (iconSize + 4).clamp(gap == null ? 32 : 24, 40).toDouble();
  static double outsideSideWidth(double iconSize, {double? gap}) =>
      outsideButtonWidth(iconSize, gap: gap) + (gap ?? 0);

  @override
  Widget build(BuildContext context) {
    final vertical = position == 'top' || position == 'bottom';
    // Missing settings retain the old overlay-sides / external-row behavior.
    final outside =
        placement == 'outside' || (placement != 'inside' && vertical);
    final arrows = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [previous, next],
    );
    if (outside) {
      if (vertical) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (position == 'top') ...[
              arrows,
              if (gap != null) SizedBox(height: gap),
            ],
            child,
            if (position == 'bottom') ...[
              if (gap != null) SizedBox(height: gap),
              arrows,
            ],
          ],
        );
      }
      return Row(
        children: [
          SizedBox(
            width: sideWidth,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: previous,
            ),
          ),
          Expanded(child: child),
          SizedBox(
            width: sideWidth,
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: next,
            ),
          ),
        ],
      );
    }
    return Stack(
      children: [
        if (placement == 'inside')
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: child,
          )
        else
          child,
        if (vertical)
          Positioned(
            left: 0,
            right: 0,
            top: position == 'top' ? 0 : null,
            bottom: position == 'bottom' ? 0 : null,
            child: arrows,
          )
        else ...[
          PositionedDirectional(
            start: 0,
            top: 0,
            bottom: 0,
            child: Center(child: previous),
          ),
          PositionedDirectional(
            end: 0,
            top: 0,
            bottom: 0,
            child: Center(child: next),
          ),
        ],
      ],
    );
  }
}
