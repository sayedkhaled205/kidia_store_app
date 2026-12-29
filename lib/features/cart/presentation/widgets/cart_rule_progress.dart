import 'package:flutter/material.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/cart_totals.dart';
import 'package:mobishop_store_app/features/cart/domain/entities/rule_progress.dart';
import 'package:mobishop_store_app/features/cart/presentation/widgets/cart_money.dart';

class CartRuleProgress extends StatelessWidget {
  const CartRuleProgress({
    super.key,
    required this.progress,
    required this.currency,
  });

  final RuleProgress progress;
  final CartCurrency currency;

  String _reward(bool ar) {
    final label = progress.reward;
    if (RegExp(r'^\d+(?:\.\d+)?%$').hasMatch(label)) {
      return ar ? 'خصم \u2066$label\u2069' : '$label off';
    }
    if (!ar) return label;
    if (label == 'Cheapest item free') return 'أرخص قطعة مجانًا';
    if (label == '1 free') return 'قطعة مجانًا';
    final match = RegExp(
      r'^(\d+(?:\.\d+)?(?: [A-Z]{3})?) (off per item|off|each|per set|free)$',
    ).firstMatch(label);
    if (match == null) return label;
    final value = '\u2066${match[1]}\u2069';
    return switch (match[2]) {
      'off per item' => 'خصم $value لكل قطعة',
      'off' => 'خصم $value',
      'each' => '$value للقطعة',
      'per set' => '$value للمجموعة',
      'free' => '$value مجانًا',
      _ => label,
    };
  }

  String _message(bool ar) {
    if (progress.earned &&
        progress.byQuantity &&
        progress.goal == 1 &&
        progress.reward.endsWith('%')) {
      return ar
          ? 'الخصم على المنتجات المشمولة فقط'
          : 'Applied to eligible items';
    }
    if (progress.earned) return ar ? 'تم تطبيق الخصم' : 'Discount applied';
    if (progress.remaining == 0) {
      return ar
          ? 'وصلت للحد المطلوب، والخصم لسه ما اتطبقش'
          : 'Target reached · discount not yet applied';
    }
    if (progress.byQuantity) {
      final count = progress.remaining.toInt();
      if (!ar) return count == 1 ? 'Add 1 more item' : 'Add $count more items';
      if (count == 1) return 'فاضل قطعة واحدة';
      if (count == 2) return 'فاضل قطعتين';
      return 'فاضل $count ${count % 100 >= 3 && count % 100 <= 10 ? "قطع" : "قطعة"}';
    }
    final minor = progress.remaining
        .toStringAsFixed(currency.minorUnit.clamp(0, 18))
        .replaceAll('.', '');
    final money = formatCartMoney(minor, currency);
    return ar ? 'فاضل \u2068$money\u2069' : 'Add $money more';
  }

  @override
  Widget build(BuildContext context) {
    if (!progress.byQuantity &&
        progress.currency.toUpperCase() != currency.code.toUpperCase()) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final customColor = progress.color;
    final accent = customColor == null
        ? theme.colorScheme.primary
        : Color(customColor);
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final surface = Color.alphaBlend(
      accent.withValues(alpha: dark ? .12 : .055),
      colors.surface,
    );
    final tile = Color.alphaBlend(
      accent.withValues(alpha: dark ? .22 : .12),
      surface,
    );
    final accentLight = accent.computeLuminance();
    final onAccent = accentLight > .179 ? Colors.black : Colors.white;
    final tileLight = tile.computeLuminance();
    final ratio = (accentLight + .05) / (tileLight + .05);
    final iconColor = ratio > 1 / 3 && ratio < 3
        ? Color.alphaBlend(colors.onSurface.withValues(alpha: .4), accent)
        : accent;
    final icon = Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: tile,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        progress.earned
            ? Icons.check_circle_rounded
            : Icons.card_giftcard_outlined,
        size: 22,
        color: iconColor,
      ),
    );
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _reward(ar),
          style: theme.textTheme.titleSmall?.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          _message(ar),
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
    final pill = DecoratedBox(
      decoration: ShapeDecoration(color: accent, shape: const StadiumBorder()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          '${progress.percent}%',
          textDirection: TextDirection.ltr,
          style: theme.textTheme.labelMedium?.copyWith(
            color: onAccent,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
    final goal = progress.goal;
    final segments =
        progress.byQuantity && goal >= 2 && goal <= 10 && goal % 1 == 0
        ? goal.toInt()
        : 1;
    final target = segments > 1
        ? (goal - progress.remaining) / goal
        : progress.percent / 100;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: surface,
          border: Border.all(color: accent.withValues(alpha: .20)),
          borderRadius: BorderRadius.circular(17),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, size) {
                  final scale = MediaQuery.textScalerOf(context).scale(14);
                  if (size.maxWidth < 100 + scale * 9) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            icon,
                            Flexible(child: pill),
                          ],
                        ),
                        const SizedBox(height: 7),
                        copy,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      icon,
                      const SizedBox(width: 11),
                      Expanded(child: copy),
                      const SizedBox(width: 8),
                      pill,
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              ExcludeSemantics(
                child: ClipPath(
                  clipBehavior: segments == 1 ? Clip.none : Clip.antiAlias,
                  clipper: _Segments(segments),
                  child: TweenAnimationBuilder<double>(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    tween: Tween(end: target),
                    builder: (_, value, _) => LinearProgressIndicator(
                      value: value,
                      color: accent,
                      minHeight: 7,
                      stopIndicatorRadius: 0,
                      trackGap: 0,
                      backgroundColor: Color.alphaBlend(
                        accent.withValues(alpha: .11),
                        colors.onSurface.withValues(alpha: .085),
                      ),
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Center each gap on a unit boundary so the same clip works for both directions.
class _Segments extends CustomClipper<Path> {
  const _Segments(this.count);
  final int count;

  @override
  Path getClip(Size size) {
    final path = Path();
    final width = size.width / count;
    final gap = width < 8 ? width / 6 : 1.5;
    for (var i = 0; i < count; i++) {
      final rect = Rect.fromLTRB(
        i * width + (i == 0 ? 0 : gap),
        0,
        (i + 1) * width - (i == count - 1 ? 0 : gap),
        size.height,
      );
      path.addRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(size.height / 2)),
      );
    }
    return path;
  }

  @override
  bool shouldReclip(_Segments oldClipper) => oldClipper.count != count;
}
