import 'package:flutter/material.dart';

import '../features/page_builder/domain/cms_page_layout.dart';

/// The common square keeps the tab centers independent of glyph and label width.
class FooterNavigationIcon extends StatelessWidget {
  const FooterNavigationIcon({
    super.key,
    required this.footer,
    required this.itemId,
    required this.selected,
    required this.icon,
    required this.color,
    required this.size,
    required this.boxSize,
  });

  final CmsPageComponent footer;
  final String itemId;
  final bool selected;
  final IconData icon;
  final Color color;
  final double size;
  final double boxSize;

  static final _hex = RegExp(r'^#?([0-9A-Fa-f]{6})$');

  Color? _customColor(String name) {
    if (!footer.boolean('${itemId}_use_custom_$name', false)) return null;
    final raw = footer.string('${itemId}_$name', '').trim();
    final match = _hex.firstMatch(raw);
    return match == null ? null : Color(int.parse('FF${match[1]}', radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final outline = _customColor('icon_color') ?? color;
    final fill = _customColor('icon_fill_color');
    final artwork = fill == null
        ? Icon(icon, color: outline, size: _glyphSize(icon))
        : _filledIcon(context, outline, fill);
    // The heart and house have a shorter ink height than the square grid.
    // Adjust their artwork around its center without moving labels or hit areas.
    final scaleY = switch (icon) {
      Icons.home_outlined ||
      Icons.favorite_rounded ||
      Icons.favorite_border_rounded => 1.08,
      Icons.home_rounded => 1.04,
      _ => 1.0,
    };
    return SizedBox.square(
      key: Key('cms-bottom-nav-icon-box-$itemId'),
      dimension: boxSize,
      child: Center(
        child: scaleY == 1
            ? artwork
            : Transform.scale(scaleY: scaleY, child: artwork),
      ),
    );
  }

  // The ink bounds of Material glyphs differ at the same nominal size.
  double _glyphSize(IconData glyph) {
    final double scale = switch (glyph) {
      Icons.home_outlined => 0.94,
      Icons.grid_view_rounded || Icons.grid_view_outlined => 0.97,
      Icons.percent_rounded ||
      Icons.person_rounded ||
      Icons.person_outline_rounded => 1.10,
      Icons.favorite_rounded || Icons.favorite_border_rounded => 0.91,
      _ => 1,
    };
    return (size * scale).clamp(0, boxSize).toDouble();
  }

  Widget _filledIcon(BuildContext context, Color outline, Color fill) {
    if (icon == Icons.local_fire_department_outlined ||
        icon == Icons.local_fire_department_rounded) {
      return CustomPaint(
        size: Size.square(size),
        painter: FooterFlamePainter(outline, fill, selected),
      );
    }
    // Outline and solid glyphs don't always share contours. Stroke the exact
    // same solid glyph behind the fill so both layers line up in every variant.
    final glyph = switch (icon) {
      Icons.home_outlined => Icons.home_rounded,
      Icons.other_houses_outlined => Icons.other_houses,
      Icons.grid_view_outlined => Icons.grid_view_rounded,
      Icons.view_list_outlined => Icons.view_list,
      Icons.category_outlined => Icons.category,
      Icons.favorite_border_rounded => Icons.favorite_rounded,
      Icons.bookmark_border => Icons.bookmark,
      Icons.manage_accounts_outlined => Icons.manage_accounts,
      Icons.account_circle_outlined => Icons.account_circle,
      Icons.person_outline_rounded => Icons.person_rounded,
      Icons.sell_outlined => Icons.sell_rounded,
      Icons.confirmation_number_outlined => Icons.confirmation_number_rounded,
      Icons.manage_search_outlined => Icons.manage_search,
      Icons.shopping_cart_outlined => Icons.shopping_cart,
      Icons.shopping_basket_outlined => Icons.shopping_basket,
      Icons.shopping_bag_outlined => Icons.shopping_bag,
      Icons.inventory_2_outlined => Icons.inventory_2,
      Icons.receipt_long_outlined => Icons.receipt_long,
      _ => icon,
    };
    final glyphSize = _glyphSize(glyph) * .90;
    final stroke = RichText(
      overflow: TextOverflow.visible,
      text: TextSpan(
        text: String.fromCharCode(glyph.codePoint),
        style: TextStyle(
          inherit: false,
          fontSize: glyphSize,
          fontFamily: glyph.fontFamily,
          package: glyph.fontPackage,
          height: 1,
          leadingDistribution: TextLeadingDistribution.even,
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = size * (selected ? .11 : .08)
            ..color = outline,
        ),
      ),
    );
    return ExcludeSemantics(
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (glyph.matchTextDirection &&
              Directionality.of(context) == TextDirection.rtl)
            Transform.flip(flipX: true, child: stroke)
          else
            stroke,
          Icon(glyph, size: glyphSize, color: fill),
        ],
      ),
    );
  }
}

/// A transparent inner flame stays legible on light and dark footer backgrounds.
class FooterFlamePainter extends CustomPainter {
  const FooterFlamePainter(this.outline, this.fill, this.selected);

  final Color outline;
  final Color fill;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    final flame = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(12, 2)
      ..cubicTo(12, 5.5, 15, 7, 15.8, 9.5)
      ..quadraticBezierTo(17.1, 8, 17.1, 6.7)
      ..cubicTo(23.2, 14, 19.6, 22, 12, 22)
      ..cubicTo(5.9, 22, 2.1, 16.4, 4.9, 10.4)
      ..quadraticBezierTo(6.6, 6.5, 12, 2)
      ..close()
      ..moveTo(12, 12.5)
      ..cubicTo(11, 14.1, 9.2, 15.7, 9.2, 17.2)
      ..cubicTo(9.2, 20.7, 14.8, 20.7, 14.8, 17.2)
      ..quadraticBezierTo(14.8, 15.4, 12, 12.5)
      ..close();
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(flame, Paint()..color = fill);
    canvas.drawPath(
      flame,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = selected ? 1.9 : 1.45
        ..color = outline,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(FooterFlamePainter oldDelegate) =>
      outline != oldDelegate.outline ||
      fill != oldDelegate.fill ||
      selected != oldDelegate.selected;
}
