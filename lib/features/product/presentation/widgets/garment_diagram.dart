import 'dart:math' as math;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import '../size_chart_measurements.dart';

/// All measurements are drawn in garment coordinates, including in RTL.
/// Keeping the art local avoids downloading a second set of product images.
class GarmentDiagram extends StatelessWidget {
  const GarmentDiagram({super.key, required this.guide, required this.ink});
  final GarmentGuide guide;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final pants = guide.garment == Garment.pants;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: AspectRatio(
          aspectRatio: (pants ? 174 : 240) / 224,
          child: CustomPaint(
            key: Key('size-diagram-${guide.garment.name}'),
            painter: _Pattern(
              guide,
              ink,
              DefaultTextStyle.of(context).style.fontFamily,
            ),
          ),
        ),
      ),
    );
  }
}

class _Pattern extends CustomPainter {
  _Pattern(this.guide, this.ink, this.fontFamily);
  final String? fontFamily;
  final GarmentGuide guide;
  final Color ink;
  final _outline = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.55
    ..color = const Color(0xff314650);
  final _stitch = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .9
    ..color = const Color(0xff789399);
  final _white = Paint()..color = Colors.white;

  @override
  void paint(Canvas canvas, Size size) {
    final garment = guide.garment;
    final pants = garment == Garment.pants;
    canvas.save();
    final scale = math.min(size.width / (pants ? 174 : 240), size.height / 224);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-120, -112);
    canvas.save();
    if (pants) {
      canvas.translate(36, 0);
      canvas.scale(.7, 1);
    }
    final field = Path()
      ..moveTo(24, 85)
      ..cubicTo(31, 23, 75, 5, 134, 10)
      ..cubicTo(212, 15, 210, 53, 226, 118)
      ..cubicTo(243, 188, 203, 223, 132, 214)
      ..cubicTo(56, 205, -12, 242, 24, 85)
      ..close();
    canvas.drawPath(field, Paint()..color = ink.withValues(alpha: .11));
    canvas.restore();
    void star(double x, double y, double r) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y - r)
          ..quadraticBezierTo(x + 1, y - 1, x + r, y)
          ..quadraticBezierTo(x + 1, y + 1, x, y + r)
          ..quadraticBezierTo(x - 1, y + 1, x - r, y)
          ..quadraticBezierTo(x - 1, y - 1, x, y - r),
        Paint()..color = ink.withValues(alpha: .48),
      );
    }

    star(pants ? 54 : 30, 47, 6);
    star(pants ? 189 : 196, 195, 5);
    star(pants ? 196 : 204, 187, 2.5);
    switch (garment) {
      case Garment.pants:
        _trousers(canvas);
      case Garment.fabric:
        _fabric(canvas);
      default:
        _upper(canvas, garment);
    }
    _arrows(canvas, garment, scale);
    canvas.restore();
  }

  void _piece(Canvas c, Path path) {
    c.drawPath(path, _white);
    c.drawPath(path, _outline);
  }

  void _trousers(Canvas c) {
    _piece(
      c,
      Path()
        ..moveTo(72, 35)
        ..quadraticBezierTo(120, 40, 168, 35)
        ..lineTo(176, 88)
        ..lineTo(184, 201)
        ..quadraticBezierTo(163, 206, 141, 204)
        ..lineTo(120, 106)
        ..lineTo(99, 204)
        ..quadraticBezierTo(77, 206, 56, 201)
        ..lineTo(64, 88)
        ..close(),
    );
    c.drawPath(
      Path()
        ..moveTo(71, 48)
        ..quadraticBezierTo(120, 53, 169, 48)
        ..moveTo(120, 51)
        ..lineTo(120, 106)
        ..moveTo(129, 51)
        ..lineTo(129, 73)
        ..quadraticBezierTo(129, 80, 120, 82),
      _stitch,
    );
    c.drawCircle(const Offset(120, 44), 2.1, _outline);
    for (final flip in [false, true]) {
      c.save();
      if (flip) {
        c.translate(240, 0);
        c.scale(-1, 1);
      }
      c.drawPath(
        Path()
          ..moveTo(68, 74)
          ..quadraticBezierTo(85, 67, 89, 49)
          ..moveTo(68, 77)
          ..quadraticBezierTo(88, 70, 92, 50)
          ..moveTo(72, 74)
          ..lineTo(60, 201)
          ..moveTo(56, 195)
          ..quadraticBezierTo(81, 200, 100, 198)
          ..moveTo(98, 202)
          ..lineTo(118, 107),
        _stitch,
      );
      _piece(
        c,
        Path()
          ..moveTo(93, 37)
          ..lineTo(98, 37)
          ..lineTo(96, 53)
          ..lineTo(91, 53)
          ..close(),
      );
      // Patch pocket and flap.
      final pocket = Path()
        ..moveTo(65, 106)
        ..lineTo(94, 109)
        ..lineTo(91, 139)
        ..lineTo(76, 142)
        ..lineTo(63, 137)
        ..close();
      c.drawPath(pocket, _white);
      c.drawPath(pocket, _stitch);
      c.drawPath(
        Path()
          ..moveTo(65, 115)
          ..lineTo(93, 118)
          ..moveTo(68, 117)
          ..lineTo(66, 136)
          ..lineTo(76, 139)
          ..lineTo(89, 137)
          ..lineTo(91, 119),
        _stitch,
      );
      c.restore();
    }
  }

  void _upper(Canvas c, Garment garment) {
    final jacket = garment == Garment.jacket;
    final romper = garment == Garment.romper;
    final dress = garment == Garment.dress;
    final cloth = Path()
      ..moveTo(92, 32)
      ..lineTo(60, 43)
      ..quadraticBezierTo(53, 46, 50, 58)
      ..lineTo(13, 155)
      ..lineTo(44, 166)
      ..lineTo(76, 85);
    if (romper) {
      cloth
        ..quadraticBezierTo(71, 121, 75, 186)
        ..cubicTo(53, 196, 65, 212, 96, 205)
        ..quadraticBezierTo(108, 202, 108, 185)
        ..quadraticBezierTo(109, 144, 120, 144)
        ..quadraticBezierTo(131, 144, 132, 185)
        ..quadraticBezierTo(132, 202, 144, 205)
        ..cubicTo(175, 212, 187, 196, 165, 186)
        ..quadraticBezierTo(169, 121, 164, 85);
    } else if (dress) {
      cloth
        ..lineTo(79, 113)
        ..lineTo(47, 190)
        ..quadraticBezierTo(120, 211, 193, 190)
        ..lineTo(161, 113)
        ..lineTo(164, 85);
    } else {
      cloth
        ..lineTo(71, 182)
        ..quadraticBezierTo(120, 188, 169, 182)
        ..lineTo(164, 85);
    }
    cloth
      ..lineTo(196, 166)
      ..lineTo(227, 155)
      ..lineTo(190, 58)
      ..quadraticBezierTo(187, 46, 180, 43)
      ..lineTo(148, 32)
      ..quadraticBezierTo(120, 39, 92, 32)
      ..close();
    _piece(c, cloth);
    for (final flip in [false, true]) {
      c.save();
      if (flip) {
        c.translate(240, 0);
        c.scale(-1, 1);
      }
      c.drawPath(
        Path()
          ..moveTo(60, 43)
          ..quadraticBezierTo(75, 56, 76, 85)
          ..moveTo(17, 144)
          ..lineTo(48, 155)
          ..moveTo(18, 141)
          ..lineTo(49, 152),
        _stitch,
      );
      if (romper) {
        c.drawPath(
          Path()
            ..moveTo(75, 186)
            ..quadraticBezierTo(94, 194, 108, 185),
          _stitch,
        );
      } else if (jacket) {
        c.drawPath(
          Path()
            ..moveTo(75, 75)
            ..lineTo(120, 75)
            ..moveTo(82, 76)
            ..lineTo(82, 101)
            ..lineTo(96, 106)
            ..lineTo(110, 101)
            ..lineTo(110, 76)
            ..moveTo(82, 84)
            ..lineTo(96, 89)
            ..lineTo(110, 84)
            ..moveTo(88, 124)
            ..lineTo(81, 154)
            ..lineTo(86, 155)
            ..lineTo(93, 125)
            ..close(),
          _stitch,
        );
        c.drawCircle(const Offset(96, 84), 1.5, _outline);
      } else if (dress) {
        c.drawPath(
          Path()
            ..moveTo(79, 113)
            ..lineTo(120, 113)
            ..moveTo(94, 114)
            ..lineTo(80, 171),
          _stitch,
        );
      }
      c.restore();
    }
    if (!romper) {
      final hem = dress
          ? (Path()
              ..moveTo(50, 184)
              ..quadraticBezierTo(120, 203, 190, 184))
          : (Path()
              ..moveTo(72, jacket ? 169 : 176)
              ..quadraticBezierTo(
                120,
                jacket ? 175 : 182,
                168,
                jacket ? 169 : 176,
              ));
      c.drawPath(hem, _stitch);
    }
    if (jacket) {
      _piece(
        c,
        Path()
          ..moveTo(92, 32)
          ..lineTo(99, 25)
          ..quadraticBezierTo(120, 21, 141, 25)
          ..lineTo(148, 32)
          ..lineTo(144, 64)
          ..lineTo(120, 49)
          ..lineTo(96, 64)
          ..close(),
      );
      c.drawPath(
        Path()
          ..moveTo(99, 25)
          ..lineTo(120, 49)
          ..lineTo(141, 25)
          ..moveTo(116, 52)
          ..lineTo(116, 184)
          ..moveTo(124, 52)
          ..lineTo(124, 184),
        _stitch,
      );
      for (var i = 0; i < 6; i++) {
        c.drawCircle(Offset(120, 63 + 22.0 * i), 2, _outline);
      }
    } else {
      c.drawPath(
        Path()
          ..moveTo(92, 32)
          ..cubicTo(94, 67, 146, 67, 148, 32)
          ..moveTo(98, 34)
          ..cubicTo(102, 59, 138, 59, 142, 34),
        _outline,
      );
      if (romper) {
        c.drawPath(
          Path()
            ..moveTo(120, 59)
            ..lineTo(120, 144),
          _stitch,
        );
        for (var i = 0; i < 5; i++) {
          c.drawCircle(Offset(120, 68 + 16.0 * i), 1.65, _outline);
        }
      }
    }
  }

  void _fabric(Canvas c) {
    final rect = RRect.fromRectAndRadius(
      const Rect.fromLTRB(53, 37, 187, 195),
      const Radius.circular(6),
    );
    c.drawRRect(rect, _white);
    c.drawRRect(rect, _outline);
    c.drawRRect(rect.deflate(6), _stitch);
  }

  void _arrows(Canvas c, Garment garment, double scale) {
    final pants = garment == Garment.pants;
    final fabric = garment == Garment.fabric;
    final lower = garment == Garment.romper
        ? 205.0
        : garment == Garment.dress
        ? 198.0
        : 183.0;
    final spans = <(Offset, Offset, double), List<int>>{};
    for (final mark in guide.marks) {
      final span = switch (mark.measure) {
        Measure.shoulders => (const Offset(60, 16), const Offset(180, 16), .5),
        Measure.chest => (const Offset(76, 88), const Offset(164, 88), .36),
        Measure.sleeve => (const Offset(190, 42), const Offset(233, 145), .56),
        Measure.waist || Measure.around =>
          pants
              ? (const Offset(72, 20), const Offset(168, 20), .5)
              : (const Offset(78, 113), const Offset(162, 113), .38),
        Measure.rise => (const Offset(120, 38), const Offset(120, 105), .5),
        Measure.width =>
          fabric
              ? (const Offset(53, 110), const Offset(187, 110), .5)
              : pants
              ? (const Offset(67, 81), const Offset(173, 81), .25)
              : (const Offset(73, 127), const Offset(167, 127), .3),
        Measure.length || Measure.total || Measure.top || Measure.pants =>
          pants
              ? (const Offset(180, 35), const Offset(197, 202), .56)
              : fabric
              ? (const Offset(162, 37), const Offset(162, 195), .7)
              : (const Offset(146, 34), Offset(146, lower), .72),
      };
      (spans[span] ??= []).add(mark.number);
    }
    final markers = <int, Offset>{};
    for (final entry in spans.entries) {
      final (from, to, position) = entry.key;
      final delta = to - from;
      final unit = delta / delta.distance;
      final normal = Offset(-unit.dy, unit.dx);
      final path = Path()
        ..moveTo(from.dx, from.dy)
        ..lineTo(to.dx, to.dy);
      for (final (point, dir) in [(from, unit), (to, -unit)]) {
        final center = point + dir * 5.8;
        final a = center + normal * 3.4, b = center - normal * 3.4;
        path
          ..moveTo(a.dx, a.dy)
          ..lineTo(point.dx, point.dy)
          ..lineTo(b.dx, b.dy);
      }
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      c.drawPath(
        path,
        line
          ..color = Colors.white
          ..strokeWidth = 4.5,
      );
      c.drawPath(
        path,
        line
          ..color = ink
          ..strokeWidth = 2.2,
      );
      // Synonyms may refer to the same span. Keep both column numbers legible.
      final count = entry.value.length;
      for (int i = 0; i < count; i++) {
        final at = count == 1 ? position : (i + 1) / (count + 1);
        markers[entry.value[i]] = from + delta * at;
      }
    }
    // Small illustrations still need distinguishable numbers. Limit the
    // expansion where two measurement arrows are close together.
    final markerScale = (.72 / scale).clamp(1.0, 1.25).toDouble();
    for (final entry in markers.entries) {
      c.drawCircle(entry.value, 12 * markerScale, _white);
      c.drawCircle(entry.value, 10.7 * markerScale, Paint()..color = ink);
      final text = TextPainter(
        text: TextSpan(
          text: entry.key.toString(),
          style: TextStyle(
            color: Colors.white,
            fontFamily: fontFamily,
            fontWeight: FontWeight.w700,
            fontSize: (entry.key < 10 ? 14 : 11) * markerScale,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(c, entry.value - Offset(text.width / 2, text.height / 2));
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(_Pattern oldDelegate) =>
      guide.garment != oldDelegate.guide.garment ||
      !listEquals(guide.marks, oldDelegate.guide.marks) ||
      ink != oldDelegate.ink ||
      fontFamily != oldDelegate.fontFamily;
}
