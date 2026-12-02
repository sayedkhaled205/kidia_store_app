import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_policy.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_runtime.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_service.dart';

const all = TelemetryChoices(
  analytics: true,
  advertising: true,
  crashes: true,
  performance: true,
);
const runtime = TelemetryRuntime(available: all);
CommerceTelemetryEvent event([String name = 'view_item', String? id]) =>
    CommerceTelemetryEvent(
      name: name,
      currency: 'EGP',
      value: 120,
      items: [const CommerceTelemetryItem(id: '17', price: 120, quantity: 1)],
      transactionId: id,
    );

class Sink implements TelemetrySink {
  final sent = <String>[];
  final configurations = <TelemetryChoices>[];
  Completer<void>? block;
  bool failAnalytics = false;
  bool failConfiguration = false;
  @override
  Future<TelemetryChoices> configure(
    TelemetryRuntime runtime,
    TelemetryChoices choices, {
    required bool Function() isCurrent,
  }) async {
    await block?.future;
    if (failConfiguration) throw StateError('test');
    if (!isCurrent()) return const TelemetryChoices();
    configurations.add(choices);
    return choices;
  }

  @override
  Future<void> event(String provider, CommerceTelemetryEvent value) async {
    sent.add('$provider:${value.name}:${value.transactionId ?? ''}');
    if (provider == 'analytics' && failAnalytics) throw StateError('test');
  }

  @override
  Future<void> error(
    Object e,
    StackTrace s, {
    required bool fatal,
    required bool Function() isCurrent,
  }) async {}
  @override
  Future<Future<void> Function()?> startTrace(
    String n, {
    required bool Function() isCurrent,
  }) async => () async {};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('no pre-consent replay and both gates required', () async {
    final sink = Sink();
    final service = TelemetryService(sink: sink, store: 'a');
    service.track(event());
    await service.configure(runtime, const TelemetryChoices());
    service.track(event());
    await service.configure(const TelemetryRuntime(), all);
    service.track(event());
    await service.configure(runtime, all);
    await service.drain();
    expect(sink.sent, isEmpty);
    service.track(event());
    await service.drain();
    expect(sink.sent, hasLength(2));
    service.dispose();
  });
  test('withdrawal drops already queued events', () async {
    final sink = Sink();
    final service = TelemetryService(sink: sink, store: 'a');
    await service.configure(runtime, all);
    service.track(event());
    await service.configure(runtime, const TelemetryChoices());
    await service.drain();
    expect(sink.sent, isEmpty);
    service.dispose();
  });
  test('late grant cannot beat a later withdrawal', () async {
    final sink = Sink()..block = Completer<void>();
    final service = TelemetryService(sink: sink, store: 'a');
    final grant = service.configure(runtime, all);
    await Future<void>.delayed(Duration.zero);
    final revoke = service.configure(runtime, const TelemetryChoices());
    sink.block!.complete();
    await Future.wait([grant, revoke]);
    expect(sink.configurations.every((v) => !v.any), isTrue);
    service.track(event());
    await service.drain();
    expect(sink.sent, isEmpty);
    service.dispose();
  });
  test('purchase is once per provider, store and durable order', () async {
    final sink = Sink();
    final service = TelemetryService(sink: sink, store: 'a');
    await service.configure(runtime, all);
    service.track(event('purchase', '100'));
    service.track(event('purchase', '100'));
    await service.drain();
    expect(sink.sent, hasLength(2));
    service.dispose();
    final next = TelemetryService(sink: sink, store: 'a');
    await next.configure(runtime, all);
    next.track(event('purchase', '100'));
    await next.drain();
    expect(sink.sent, hasLength(2));
    final other = TelemetryService(sink: sink, store: 'b');
    await other.configure(runtime, all);
    other.track(event('purchase', '100'));
    await other.drain();
    expect(sink.sent, hasLength(4));
    next.dispose();
    other.dispose();
  });
  test(
    'ambiguous delivery is not replayed and does not suppress other provider',
    () async {
      final sink = Sink()..failAnalytics = true;
      final service = TelemetryService(sink: sink, store: 'a');
      await service.configure(runtime, all);
      service.track(event('purchase', '101'));
      await service.drain();
      service.track(event('purchase', '101'));
      await service.drain();
      expect(sink.sent, ['analytics:purchase:101', 'meta:purchase:101']);
      service.dispose();
    },
  );
  test('provider failure and dispose stay closed', () async {
    final sink = Sink()..failConfiguration = true;
    final service = TelemetryService(sink: sink, store: 'a');
    await service.configure(runtime, all);
    service.track(event());
    await service.drain();
    expect(sink.sent, isEmpty);
    service.dispose();
    sink.failConfiguration = false;
    await service.configure(runtime, all);
    service.track(event());
    await service.drain();
    expect(sink.sent, isEmpty);
  });
}
