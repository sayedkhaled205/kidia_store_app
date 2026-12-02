import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_host.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_policy.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_preferences.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_runtime.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_service.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/core/push/push_bootstrap_config.dart';

class _Sink implements TelemetrySink {
  final calls = <(TelemetryRuntime, TelemetryChoices)>[];
  @override
  Future<TelemetryChoices> configure(
    TelemetryRuntime runtime,
    TelemetryChoices choices, {
    required bool Function() isCurrent,
  }) async {
    calls.add((runtime, choices));
    return choices;
  }

  @override
  Future<void> event(String provider, CommerceTelemetryEvent event) async {}
  @override
  Future<void> error(
    Object error,
    StackTrace stack, {
    required bool fatal,
    required bool Function() isCurrent,
  }) async {}
  @override
  Future<Future<void> Function()?> startTrace(
    String name, {
    required bool Function() isCurrent,
  }) async => null;
}

void main() {
  testWidgets(
    'pending preferences do not decide the fate of saved crash reports',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'mobishop.telemetry.choices.v1:${AppConfig.apiBaseUrl}':
            '{"crashes":true}',
      });
      final storage = Completer<SharedPreferences>();
      final sink = _Sink();
      final service = TelemetryService(
        sink: sink,
        store: 'https://fixture.invalid',
      );
      final scope = ProviderContainer(
        overrides: [
          telemetryServiceProvider.overrideWithValue(service),
          telemetryPreferencesProvider.overrideWithValue(storage.future),
          telemetryRuntimeProvider.overrideWith(
            (_) async => const TelemetryRuntime(
              available: TelemetryChoices(crashes: true),
              firebase: FirebaseClientOptions(
                apiKey: 'public',
                appId: 'app',
                messagingSenderId: 'sender',
                projectId: 'fixture',
              ),
            ),
          ),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: const TelemetryHost(child: MaterialApp(home: SizedBox())),
        ),
      );
      await tester.pumpAndSettle();
      expect(sink.calls, isNotEmpty);
      expect(
        sink.calls.every((call) => call.$1.firebase == null && !call.$2.any),
        true,
      );
      storage.complete(await SharedPreferences.getInstance());
      await tester.pumpAndSettle();
      expect(sink.calls.last.$1.firebase, isNotNull);
      expect(sink.calls.last.$2.crashes, true);
      await tester.pumpWidget(const SizedBox());
      scope.dispose();
      service.dispose();
    },
  );
}
