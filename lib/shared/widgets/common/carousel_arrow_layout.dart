import 'package:flutter/material.dart';

/// Uses real gutters for outside arrows so clipping parents retain hit targets.
class CarouselArrowLayout extends StatelessWidget {
  const CarouselArrowLayout({
    required this.child,
    required this.previous,
    required this.next,
    required this.position,
    this.placement,
    super.key,
  });

  final Widget child, previous, next;
  final String position;
  final String? placement;
  static const double sideGutter = 56;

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
            if (position == 'top') arrows,
            child,
            if (position == 'bottom') arrows,
          ],
        );
      }
      return Row(
        children: [
          SizedBox(width: sideGutter, child: previous),
          Expanded(child: child),
          SizedBox(width: sideGutter, child: next),
        ],
      );
    }
    return Stack(
      children: [
        if (placement == 'inside')
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: sideGutter),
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
