import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_policy.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_runtime.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_identity.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_commerce.dart';
import 'package:mobishop_store_app/core/push/push_bootstrap_config.dart';

void main() {
  const item = CommerceTelemetryItem(id: '17', price: 12, quantity: 1);
  test('optional collection starts off and accepts strict booleans only', () {
    expect(const TelemetryChoices().any, isFalse);
    expect(
      TelemetryChoices.fromJson({'analytics': 'true', 'advertising': 1}).any,
      isFalse,
    );
    expect(
      const TelemetryChoices(
        analytics: true,
      ).intersect(const TelemetryChoices(advertising: true)).any,
      isFalse,
    );
  });
  test(
    'no arbitrary event or customer fields; transaction only on purchase',
    () {
      for (final name in ['view_item', 'add_to_cart', 'begin_checkout']) {
        expect(
          CommerceTelemetryEvent(
            name: name,
            currency: 'EGP',
            value: 12,
            items: [item],
            transactionId: 'person@example.com',
          ).valid,
          isFalse,
        );
        expect(
          CommerceTelemetryEvent(
            name: name,
            currency: 'EGP',
            value: 12,
            items: [item],
            transactionId: '123',
          ).valid,
          isFalse,
        );
      }
      expect(
        CommerceTelemetryEvent(
          name: 'email',
          currency: 'EGP',
          value: 12,
          items: [item],
        ).valid,
        isFalse,
      );
      expect(
        CommerceTelemetryEvent(
          name: 'purchase',
          currency: 'EGP',
          value: 12,
          items: [item],
        ).valid,
        isFalse,
      );
      expect(
        CommerceTelemetryEvent(
          name: 'purchase',
          currency: 'EGP',
          value: 12,
          items: [item],
          transactionId: '123',
        ).valid,
        isTrue,
      );
    },
  );
  test('items are copied before queueing and monetary values are bounded', () {
    final items = [item];
    final event = CommerceTelemetryEvent(
      name: 'view_item',
      currency: 'EGP',
      value: 12,
      items: items,
    );
    items.clear();
    expect(event.valid, isTrue);
    expect(() => event.items.clear(), throwsUnsupportedError);
    expect(
      CommerceTelemetryEvent(
        name: 'view_item',
        currency: 'EGP',
        value: double.nan,
        items: [item],
      ).valid,
      isFalse,
    );
    expect(telemetryAmount('12345', 2), 123.45);
    expect(telemetryAmount('EGP120', 2), isNull);
    expect(telemetryAmount('-1', 2), isNull);
    expect(telemetryAmount('100', 7), isNull);
  });
  test('public config endpoint is bound to exact central store design URL', () {
    const path = '/v1/app-design/6990b322-e396-46bb-a188-a1e472b6bf64';
    expect(
      telemetryEndpoint('https://api.woomobile.app$path')?.path,
      contains('/app-integrations/'),
    );
    for (final url in [
      'http://api.woomobile.app$path',
      'https://other.test$path',
      'https://api.woomobile.app$path?token=x',
      'https://user@api.woomobile.app$path',
    ]) {
      expect(telemetryEndpoint(url), isNull);
    }
  });
  test('store, platform and manual Meta prerequisites are strict', () {
    final json = <String, dynamic>{
      'schema_version': 1,
      'store_origin': 'https://shop.test',
      'platform': 'android',
      'enabled': {'analytics': true, 'advertising': true},
      'meta_app_id': '123',
      'firebase': {
        'apiKey': 'public',
        'appId': '1:123:android:abcd',
        'messagingSenderId': '123',
        'projectId': 'shop',
      },
    };
    expect(
      TelemetryRuntime.parse(
        json,
        'https://other.test',
        'android',
      ).available.any,
      isFalse,
    );
    expect(
      TelemetryRuntime.parse(json, 'https://shop.test', 'ios').available.any,
      isFalse,
    );
    final config = TelemetryRuntime.parse(json, 'https://shop.test', 'android');
    expect(config.available.analytics, isTrue);
    expect(config.available.advertising, isFalse);
    json['meta_manual_events_only'] = true;
    expect(
      TelemetryRuntime.parse(
        json,
        'https://shop.test',
        'android',
      ).available.advertising,
      isTrue,
    );
  });
  test('runtime Firebase identity cannot replace compiled push project', () {
    const options = FirebaseClientOptions(
      apiKey: 'public',
      appId: '1:123:android:abcd',
      messagingSenderId: '123',
      projectId: 'shop',
    );
    expect(
      matchesTelemetryIdentity(
        options,
        project: 'shop',
        app: options.appId,
        sender: '123',
      ),
      isTrue,
    );
    expect(
      matchesTelemetryIdentity(
        options,
        project: 'other',
        app: options.appId,
        sender: '123',
      ),
      isFalse,
    );
    expect(
      matchesTelemetryIdentity(options, project: '', app: '', sender: ''),
      isFalse,
    );
  });
}
