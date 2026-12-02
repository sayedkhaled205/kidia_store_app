/// Merchant availability and device consent are independent. Neither grants
/// the other, and absent/invalid settings never opt a customer in.
class TelemetryChoices {
  const TelemetryChoices({
    this.analytics = false,
    this.advertising = false,
    this.crashes = false,
    this.performance = false,
  });
  factory TelemetryChoices.fromJson(Map<String, dynamic> json) =>
      TelemetryChoices(
        analytics: json['analytics'] == true,
        advertising: json['advertising'] == true,
        crashes: json['crashes'] == true,
        performance: json['performance'] == true,
      );
  final bool analytics, advertising, crashes, performance;
  Map<String, bool> toJson() => {
    'analytics': analytics,
    'advertising': advertising,
    'crashes': crashes,
    'performance': performance,
  };
  bool get any => analytics || advertising || crashes || performance;
  TelemetryChoices intersect(TelemetryChoices available) => TelemetryChoices(
    analytics: analytics && available.analytics,
    advertising: advertising && available.advertising,
    crashes: crashes && available.crashes,
    performance: performance && available.performance,
  );
}

class CommerceTelemetryItem {
  const CommerceTelemetryItem({
    required this.id,
    required this.price,
    required this.quantity,
  });
  final String id;
  final double price;
  final int quantity;
  bool get valid =>
      RegExp(r'^[a-zA-Z0-9:_-]{1,100}$').hasMatch(id) &&
      price.isFinite &&
      price >= 0 &&
      quantity > 0 &&
      quantity <= 100000;
  Map<String, Object> toJson() => {
    'item_id': id,
    'price': price,
    'quantity': quantity,
  };
}

/// Deliberately contains no session, URL, search, address or customer fields.
class CommerceTelemetryEvent {
  CommerceTelemetryEvent({
    required this.name,
    required this.currency,
    required this.value,
    required List<CommerceTelemetryItem> items,
    this.transactionId,
  }) : items = List.unmodifiable(items);
  final String name, currency;
  final double value;
  final List<CommerceTelemetryItem> items;
  final String? transactionId;
  bool get valid =>
      const {
        'view_item',
        'add_to_cart',
        'begin_checkout',
        'purchase',
      }.contains(name) &&
      RegExp(r'^[A-Z]{3}$').hasMatch(currency) &&
      value.isFinite &&
      value >= 0 &&
      items.isNotEmpty &&
      items.length <= 200 &&
      items.every((item) => item.valid) &&
      (name == 'purchase'
          ? RegExp(r'^[a-zA-Z0-9_-]{1,100}$').hasMatch(transactionId ?? '')
          : transactionId == null);
}
