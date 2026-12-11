import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Draws a muted diagonal across an option whose selection is disabled.
class UnavailableProductOption extends StatelessWidget {
  const UnavailableProductOption({
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.desaturate = false,
    super.key,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final bool desaturate;

  static const _grayscale = ColorFilter.matrix(<double>[
    0.2126,
    0.7152,
    0.0722,
    0,
    0,
    0.2126,
    0.7152,
    0.0722,
    0,
    0,
    0.2126,
    0.7152,
    0.0722,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]);

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _UnavailableOptionSlash(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .32),
        borderRadius: borderRadius,
      ),
      child: desaturate
          ? ColorFiltered(colorFilter: _grayscale, child: child)
          : child,
    );
  }
}

class _UnavailableOptionSlash extends CustomPainter {
  const _UnavailableOptionSlash({
    required this.color,
    required this.borderRadius,
  });

  final Color color;
  final BorderRadius borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final center = size.center(Offset.zero);
    final reach = Offset(
      math.min(size.width * .35, size.height * .40),
      size.height * .43,
    );
    canvas.save();
    canvas.clipRRect(borderRadius.toRRect(Offset.zero & size));
    canvas.drawLine(
      Offset(center.dx - reach.dx, center.dy + reach.dy),
      Offset(center.dx + reach.dx, center.dy - reach.dy),
      Paint()
        ..color = color
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_UnavailableOptionSlash oldDelegate) =>
      color != oldDelegate.color || borderRadius != oldDelegate.borderRadius;
}
