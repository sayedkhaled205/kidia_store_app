import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../size_chart_measurements.dart';
import 'garment_diagram.dart';

/// Keep the same marker colour and column numbers in the header, key and art.
Color measurementInk(Color accent) {
  final color = HSLColor.fromColor(accent);
  return color.withLightness(math.min(.29, color.lightness)).toColor();
}

class MeasurementNumber extends StatelessWidget {
  const MeasurementNumber(
    this.number,
    this.ink, {
    super.key,
    this.diameter = 20,
  });
  final int number;
  final Color ink;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: diameter,
      height: diameter,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: ink),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '$number',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: diameter * .6,
            height: 1.1,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class MeasurementGuide extends StatelessWidget {
  const MeasurementGuide({
    super.key,
    required this.guides,
    required this.ink,
    required this.textColor,
    this.compact = false,
  });
  final List<GarmentGuide> guides;
  final Color ink;
  final Color textColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final body = TextStyle(
      fontSize: compact ? 12.5 : 13,
      height: compact ? 1.23 : 1.38,
      color: textColor.withValues(alpha: .82),
    );
    Widget explain(GuideMark mark, Garment garment) {
      return MergeSemantics(
        key: Key('size-marker-${mark.number}'),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MeasurementNumber(mark.number, ink, diameter: compact ? 17 : 20),
            SizedBox(width: compact ? 5 : 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    mark.measure.label(ar),
                    style: TextStyle(
                      fontSize: compact ? 13 : 14,
                      height: compact ? 1.24 : 1.4,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                  SizedBox(height: compact ? 1 : 2),
                  Text(mark.measure.instruction(garment, ar), style: body),
                ],
              ),
            ),
          ],
        ),
      );
    }

    Widget piece(GarmentGuide guide) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final pants = guide.garment == Garment.pants;
          final beside = compact || width >= (pants ? 312 : 458) * scale;
          final diagramWidth = compact
              ? math.min(
                  width * (guide.marks.length <= 3 ? .40 : .38),
                  pants ? 165.0 : 218.0,
                )
              : beside
              ? math.min(width * .44, pants ? 194.0 : 270.0)
              : math.min(width, pants ? 174.0 : 242.0);
          final art = SizedBox(
            width: diagramWidth,
            child: GarmentDiagram(guide: guide, ink: ink),
          );
          final steps = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final mark in guide.marks) ...[
                if (mark != guide.marks.first)
                  SizedBox(height: compact ? 6 : 14),
                explain(mark, guide.garment),
              ],
            ],
          );
          if (beside) {
            return Row(
              children: [
                art,
                SizedBox(width: compact ? 8 : 12),
                Expanded(child: steps),
              ],
            );
          }
          return Column(children: [art, const SizedBox(height: 16), steps]);
        },
      );
    }

    String pieceName(Garment garment) => switch (garment) {
      Garment.pants => ar ? 'البنطلون' : 'Pants',
      Garment.jacket => ar ? 'الجاكيت' : 'Jacket',
      _ => ar ? 'التيشيرت' : 'T-shirt',
    };

    // A two-piece outfit shares one numbered key. Stacking the drawings in
    // their own column keeps a short pants key from reserving a whole row.
    Widget outfit() {
      return LayoutBuilder(
        builder: (context, constraints) {
          final artWidth = math.min(144.0, constraints.maxWidth * .33);
          return Row(
            children: [
              SizedBox(
                width: artWidth,
                child: Column(
                  children: [
                    for (final guide in guides) ...[
                      if (guide != guides.first) const SizedBox(height: 6),
                      Text(
                        pieceName(guide.garment),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: ink,
                          fontSize: 13,
                          height: 1.24,
                        ),
                      ),
                      SizedBox(
                        height: artWidth * .94,
                        child: GarmentDiagram(guide: guide, ink: ink),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  children: [
                    for (final guide in guides)
                      for (final mark in guide.marks) ...[
                        if (mark != guides.first.marks.first)
                          const SizedBox(height: 4),
                        explain(mark, guide.garment),
                      ],
                  ],
                ),
              ),
            ],
          );
        },
      );
    }

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: compact ? 10 : 22),
            Divider(color: ink.withValues(alpha: .17), height: 1),
            SizedBox(height: compact ? 8 : 18),
            Row(
              children: [
                Icon(
                  Icons.straighten_rounded,
                  color: ink,
                  size: compact ? 20 : 23,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ar ? 'طريقة القياس' : 'How to measure',
                    style: TextStyle(
                      color: textColor,
                      fontWeight: FontWeight.w700,
                      fontSize: compact ? 16 : 18,
                      height: compact ? 1.23 : null,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: compact ? 3 : 5),
            Text(
              ar
                  ? 'افرد القطعة على سطح مستوٍ وقِس بالسنتيمتر.'
                  : 'Lay the garment flat and measure in cm.',
              style: body,
            ),
            if (compact && guides.length > 1) ...[
              const SizedBox(height: 8),
              outfit(),
            ] else
              for (final guide in guides) ...[
                SizedBox(height: compact ? 8 : 16),
                if (guides.length > 1) ...[
                  if (guide != guides.first)
                    Divider(color: ink.withValues(alpha: .14), height: 20),
                  Text(
                    pieceName(guide.garment),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: ink,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                piece(guide),
              ],
            SizedBox(height: compact ? 2 : 10),
          ],
        ),
      ),
    );
  }
}
