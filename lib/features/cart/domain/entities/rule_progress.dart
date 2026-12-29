/// A server-evaluated rule for the current cart, independent of offer templates.
/// Amounts here are in major units, unlike the other Store API money fields.
class RuleProgress {
  const RuleProgress._({
    required this.id,
    required this.byQuantity,
    required this.goal,
    required this.remaining,
    required this.percent,
    required this.earned,
    required this.color,
    required this.reward,
    required this.currency,
  });

  final int id;
  final bool byQuantity;
  final num goal;
  final num remaining;
  final int percent;
  final bool earned;

  /// Null follows the active store theme, including changes after cart load.
  final int? color;
  final String reward;
  final String currency;

  static List<RuleProgress> fromExtensions(Object? extensions) {
    if (extensions case {'woomobile': {'rule_progress': final List rows}}) {
      final ids = <int>{};
      final result = <RuleProgress>[];
      for (final row in rows) {
        if (row case {
          'id': final int id,
          'metric': final String metric,
          'current': final num current,
          'goal': final num goal,
          'remaining': final num remaining,
          'percent': final int percent,
          'earned': final bool earned,
          'reward': final String reward,
        }) {
          final qty = metric == 'qty';
          final currency = row['currency'];
          if (id <= 0 ||
              (!qty && metric != 'amount') ||
              !current.isFinite ||
              current < 0 ||
              !goal.isFinite ||
              goal <= 0 ||
              !remaining.isFinite ||
              remaining < 0 ||
              remaining > goal ||
              remaining >= 1e21 ||
              (qty && remaining % 1 != 0) ||
              percent < 0 ||
              percent > 100 ||
              (remaining == 0) != (percent == 100) ||
              (earned && remaining != 0) ||
              reward.trim().isEmpty ||
              reward.length > 160 ||
              (!qty && (currency is! String || currency.trim().isEmpty)) ||
              !ids.add(id)) {
            continue;
          }
          final color = row['color'];
          result.add(
            RuleProgress._(
              id: id,
              byQuantity: qty,
              goal: goal,
              remaining: remaining,
              percent: percent,
              earned: earned,
              color:
                  row['use_brand'] != true &&
                      color is String &&
                      RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(color)
                  ? 0xff000000 | int.parse(color.substring(1), radix: 16)
                  : null,
              reward: reward.trim(),
              currency: currency is String ? currency.trim() : '',
            ),
          );
        }
      }
      return List.unmodifiable(result);
    }
    return const [];
  }
}
