import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Draws a muted diagonal across an option whose selection is disabled.
class UnavailableProductOption extends StatelessWidget {
  const UnavailableProductOption({
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.desaturate = false,
    this.verticalInset = 0,
    super.key,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final bool desaturate;

  /// Insets the slash when the option's touch target is taller than its shape.
  final double verticalInset;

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
        verticalInset: verticalInset,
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
    required this.verticalInset,
  });

  final Color color;
  final BorderRadius borderRadius;
  final double verticalInset;

  @override
  void paint(Canvas canvas, Size size) {
    final double paintHeight = size.height - verticalInset * 2;
    if (size.isEmpty || paintHeight <= 0) return;

    final center = size.center(Offset.zero);
    final reach = Offset(
      math.min(size.width * .35, paintHeight * .40),
      paintHeight * .43,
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
      color != oldDelegate.color ||
      borderRadius != oldDelegate.borderRadius ||
      verticalInset != oldDelegate.verticalInset;
}
