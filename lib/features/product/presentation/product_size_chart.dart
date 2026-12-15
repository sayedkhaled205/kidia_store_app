import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../catalog/domain/entities/catalog_product.dart';
import '../../page_builder/domain/cms_page_layout.dart';
import '../application/product_detail_controller.dart';
import 'size_chart_measurements.dart';
import 'widgets/measurement_guide.dart';

String sizeChartLabel(String label, bool arabic) {
  return switch (label.trim().toLowerCase()) {
    'size chart' || 'جدول المقاسات' => arabic ? 'جدول المقاسات' : 'Size chart',
    _ => label,
  };
}

String _description(String text, bool arabic) {
  return switch (text.trim().toLowerCase().replaceFirst(RegExp(r'[.]$'), '')) {
    'choose the size that fits you best' || 'اختر المقاس المناسب لك' =>
      arabic ? 'اختر المقاس المناسب لك' : 'Choose the size that fits you best.',
    _ => text,
  };
}

class ProductSizeChart extends StatelessWidget {
  const ProductSizeChart({
    super.key,
    required this.settings,
    required this.chart,
    required this.productName,
    this.productType = '',
    this.selected,
    this.options = const [],
  });

  final CmsPageComponent settings;
  final CatalogSizeChart chart;
  final String productName;
  final String productType;
  final String? selected;
  // Only matching, orderable variations can be selected from the chart.
  final List<ProductOptionValue> options;

  Color _color(String key, String fallback) {
    final value = settings.string(key, fallback).replaceFirst('#', '');
    final parsed = int.tryParse(value, radix: 16);
    return Color(
      0xff000000 |
          (value.length == 6 && parsed != null
              ? parsed
              : int.parse(fallback.substring(1), radix: 16)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final titleSize = (settings.number('title_size', 24) * .6)
        .clamp(13.0, 15.0)
        .toDouble();
    final unit = arabic ? 'سم' : 'cm';
    final size = arabic ? 'المقاس' : 'Size';
    final measures = chart.columns.map(Measure.parse).toList();
    final headings = [
      for (var i = 0; i < measures.length; i++)
        '${measures[i]?.label(arabic) ?? chart.columns[i]} ($unit)',
    ];
    final textColor = _color('text_color', '#1F2933');
    final rowColor = _color('row_color', '#F6F8F7');
    final accent = _color('accent_color', '#2F806E');
    final ink = measurementInk(accent);
    final description = settings.string('description', '');
    final preferredRowHeight = math.max(
      settings.number('row_height', 52).clamp(36, 80).toDouble(),
      MediaQuery.textScalerOf(context).scale(15) * 1.7 + 16,
    );
    String normalize(String value) =>
        value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');
    final bySize = {
      for (final option in options) ...{
        normalize(option.label): option.value,
        normalize(option.value): option.value,
      },
    };
    final matches = [for (final row in chart.rows) bySize[normalize(row.size)]];
    final headerColor = Color.alphaBlend(
      textColor.withValues(alpha: .06),
      rowColor,
    );
    final guides = measures.any((m) => m != null)
        ? garmentGuides(measures, productName, productType)
        : const <GarmentGuide>[];
    final showDescription =
        settings.boolean('show_description', true) && description.isNotEmpty;
    final caption = _description(description, arabic);

    Widget buildBody(BuildContext context, BoxConstraints space) {
      // This is the space left after the actual wrapped product name and
      // system insets. Never reserve a fixed fraction of the phone's height.
      final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
      const inset = 10.0;
      final width = space.maxWidth - inset * 2;
      final count = chart.rows.length;
      final compactCaption = TextStyle(
        color: textColor,
        fontSize: 13.5,
        height: 1.3,
      );
      final candidate =
          count >= 1 &&
          count <= 6 &&
          scale <= 1.15 &&
          space.maxWidth >= 320 &&
          space.maxHeight >= 410;
      double captionHeight = 0;
      if (candidate && showDescription) {
        final painter = TextPainter(
          text: TextSpan(
            text: caption,
            style: DefaultTextStyle.of(context).style.merge(compactCaption),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.localeOf(context),
        )..layout(maxWidth: width);
        captionHeight = painter.height.ceilToDouble() + 8;
        painter.dispose();
      }
      const compactHeaderHeight = 68.0;
      final remaining =
          space.maxHeight - captionHeight - compactHeaderHeight - 12;
      // Short screens can reclaim the cell padding before reducing the guide.
      final minimumRowHeight = space.maxHeight < 520 ? 30.0 : 36.0;
      final compact =
          candidate &&
          remaining >= count * minimumRowHeight + (guides.isEmpty ? 0 : 144);
      final marks = guides.fold<int>(0, (sum, g) => sum + g.marks.length);
      final guideTarget = guides.isEmpty
          ? 0.0
          : (150 + marks * 44.0 + (guides.length - 1) * 18) * scale;
      final rowHeight = compact
          ? ((remaining - guideTarget) / count)
                .clamp(minimumRowHeight, preferredRowHeight)
                .toDouble()
          : preferredRowHeight;
      final headerHeight = compact
          ? compactHeaderHeight
          : math.max(72.0, rowHeight);

      Widget cell(
        int row,
        int column,
        String text,
        double width, {
        bool swipe = false,
      }) {
        final option = row < 0 ? null : matches[row];
        final active = option != null && option == selected;
        final background = row < 0
            ? headerColor
            : active
            ? Color.alphaBlend(accent.withValues(alpha: .12), Colors.white)
            : row.isOdd
            ? rowColor
            : Colors.white;
        final numbered = row < 0 && column >= 0 && measures[column] != null;
        final labelStyle = TextStyle(
          fontSize: numbered
              ? 13
              : compact && column >= 0 && row < 0
              ? 12
              : 15,
          height: row < 0 ? 1.24 : null,
          color: active ? accent : textColor,
          fontWeight: active
              ? FontWeight.w700
              : row < 0 || column < 0
              ? FontWeight.w600
              : FontWeight.w400,
        );
        // Fit whole words before scaling a heading. In a six-column chart
        // the natural width of "Shoulder" may exceed its allocated cell.
        double minLabelWidth = 0;
        if (row < 0) {
          final painter = TextPainter(
            text: TextSpan(
              text: text,
              style: DefaultTextStyle.of(context).style.merge(labelStyle),
            ),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            locale: Localizations.localeOf(context),
          )..layout();
          minLabelWidth = painter.minIntrinsicWidth.ceilToDouble();
          painter.dispose();
        }
        final label = FittedBox(
          fit: BoxFit.scaleDown,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: row < 0
                  ? math.max(minLabelWidth, width - (numbered ? 6 : 12))
                  : double.infinity,
            ),
            child: Text(
              text.isEmpty ? '—' : text,
              textAlign: TextAlign.center,
              maxLines: row < 0 ? null : 1,
              textDirection: row < 0 || column < 0 ? null : TextDirection.ltr,
              style: labelStyle,
            ),
          ),
        );
        return Semantics(
          header: row < 0,
          selected: option == null ? null : active,
          button: option != null,
          label: column < 0 || row < 0
              ? null
              : '${chart.rows[row].size}, ${headings[column]}',
          child: SizedBox(
            width: width,
            height: row < 0 ? headerHeight : rowHeight,
            child: Material(
              color: background,
              child: InkWell(
                onTap: option == null
                    ? null
                    : () => Navigator.pop(context, option),
                child: numbered
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(3, 6, 3, 3),
                        child: Column(
                          children: [
                            MeasurementNumber(column + 1, ink, diameter: 17),
                            const SizedBox(height: 2),
                            Expanded(child: Center(child: label)),
                          ],
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: swipe
                            ? Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  label,
                                  Icon(
                                    Icons.swap_horiz_rounded,
                                    size: 19,
                                    color: ink,
                                    semanticLabel: arabic
                                        ? 'اسحب الجدول لعرض باقي القياسات'
                                        : 'Swipe to see more measurements',
                                  ),
                                ],
                              )
                            : label,
                      ),
              ),
            ),
          ),
        );
      }

      final guide = MeasurementGuide(
        key: const Key('size-chart-guide'),
        guides: guides,
        ink: ink,
        textColor: textColor,
        compact: compact,
      );
      final content = Padding(
        padding: compact
            ? const EdgeInsets.symmetric(vertical: 6, horizontal: inset)
            : const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showDescription)
              Padding(
                padding: EdgeInsets.only(bottom: compact ? 8 : 16),
                child: Text(
                  caption,
                  style: compact ? compactCaption : TextStyle(color: textColor),
                ),
              ),
            // Both panes share a vertical scroll view and identical row heights.
            // Only measurements scroll horizontally, also in right-to-left mode.
            LayoutBuilder(
              builder: (context, constraints) {
                final sizeWidth = math.min(
                  constraints.maxWidth * .34,
                  (compact ? 64 : 68) * scale,
                );
                final viewport = constraints.maxWidth - sizeWidth;
                // Fit whole measurements at either end of the scroll area.
                // Row count governs vertical fit. Extra dimensions always
                // remain horizontally scrollable at a readable width.
                final columns = (viewport / ((compact ? 78 : 88) * scale))
                    .floor();
                final visible = columns.clamp(1, headings.length);
                final columnWidth = viewport / visible;
                return Column(
                  children: [
                    Row(
                      key: const Key('size-chart-table'),
                      children: [
                        Column(
                          key: const Key('size-chart-sizes'),
                          children: [
                            cell(
                              -1,
                              -1,
                              size,
                              sizeWidth,
                              swipe: compact && visible < headings.length,
                            ),
                            for (int r = 0; r < chart.rows.length; r++)
                              cell(r, -1, chart.rows[r].size, sizeWidth),
                          ],
                        ),
                        Expanded(
                          child: DecoratedBox(
                            position: DecorationPosition.foreground,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: AlignmentDirectional.centerStart,
                                end: AlignmentDirectional.centerEnd,
                                colors: [
                                  Colors.black.withValues(alpha: .08),
                                  Colors.transparent,
                                ],
                                stops: const [0, .035],
                              ),
                            ),
                            child: SingleChildScrollView(
                              key: const Key('size-chart-measurements'),
                              scrollDirection: Axis.horizontal,
                              child: Column(
                                children: [
                                  for (int r = -1; r < chart.rows.length; r++)
                                    Row(
                                      children: [
                                        for (
                                          int c = 0;
                                          c < headings.length;
                                          c++
                                        )
                                          cell(
                                            r,
                                            c,
                                            r < 0
                                                ? headings[c]
                                                : chart.rows[r].values[c],
                                            columnWidth,
                                          ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (!compact && visible < headings.length)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.swap_horiz_rounded,
                              size: 18,
                              color: ink,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                arabic
                                    ? 'اسحب الجدول لعرض باقي القياسات'
                                    : 'Swipe to see more measurements',
                                style: TextStyle(color: ink, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
            if (guides.isNotEmpty)
              if (compact)
                Expanded(
                  child: FittedBox(
                    alignment: Alignment.topCenter,
                    fit: BoxFit.scaleDown,
                    child: SizedBox(width: width, child: guide),
                  ),
                )
              else
                guide,
          ],
        ),
      );
      return compact ? content : SingleChildScrollView(child: content);
    }

    // Let long names wrap at the device's text scale. Reserve space for
    // the table even when the name is longer than the available header.
    final header = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: kToolbarHeight,
        maxHeight: math.max(
          kToolbarHeight,
          MediaQuery.sizeOf(context).height / 3,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: kToolbarHeight,
            child: BackButton(color: textColor),
          ),
          Expanded(
            child: SingleChildScrollView(
              primary: false,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                productName.trim(),
                key: const Key('size-chart-title'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: titleSize,
                  height: 1.3,
                  color: textColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(width: kToolbarHeight),
        ],
      ),
    );
    return Scaffold(
      key: const Key('product-size-chart-content'),
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            header,
            Expanded(child: LayoutBuilder(builder: buildBody)),
          ],
        ),
      ),
    );
  }
}
