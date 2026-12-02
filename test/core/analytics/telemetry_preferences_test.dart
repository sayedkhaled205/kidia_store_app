import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_preferences.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_policy.dart';

class Storage implements SharedPreferences {
  final values = <String, String>{};
  Completer<void>? wait;
  bool fail = false;
  @override
  String? getString(String key) => values[key];
  @override
  Future<bool> setString(String key, String value) async {
    await wait?.future;
    if (fail) return false;
    values[key] = value;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  ProviderContainer container(Storage storage) => ProviderContainer(
    overrides: [
      telemetryPreferencesProvider.overrideWithValue(Future.value(storage)),
    ],
  );
  const yes = TelemetryChoices(analytics: true, performance: true);
  const no = TelemetryChoices();

  test(
    'choices survive reopening and malformed values remain disabled',
    () async {
      final disk = Storage();
      final first = container(disk);
      expect((await first.read(telemetryChoicesProvider.future)).any, false);
      await first.read(telemetryChoicesProvider.notifier).save(yes);
      first.dispose();
      final second = container(disk);
      expect(
        (await second.read(telemetryChoicesProvider.future)).analytics,
        true,
      );
      second.dispose();
      disk.values.updateAll((_, _) => '{"analytics":"true"}');
      final third = container(disk);
      addTearDown(third.dispose);
      expect((await third.read(telemetryChoicesProvider.future)).any, false);
    },
  );

  test('grant waits for persistence and rapid later withdrawal wins', () async {
    final disk = Storage()..wait = Completer<void>();
    final scope = container(disk);
    await scope.read(telemetryChoicesProvider.future);
    final controller = scope.read(telemetryChoicesProvider.notifier);
    final granting = controller.save(yes);
    expect(scope.read(telemetryChoicesProvider).value!.any, false);
    final withdrawal = controller.save(no);
    disk.wait!.complete();
    await Future.wait([granting, withdrawal]);
    expect(scope.read(telemetryChoicesProvider).value!.any, false);
    scope.dispose();
    final reopened = container(disk);
    addTearDown(reopened.dispose);
    expect((await reopened.read(telemetryChoicesProvider.future)).any, false);
  });

  test(
    'failed grant stays off and failure is surfaced to the screen',
    () async {
      final disk = Storage()..fail = true;
      final scope = container(disk);
      addTearDown(scope.dispose);
      await scope.read(telemetryChoicesProvider.future);
      await expectLater(
        scope.read(telemetryChoicesProvider.notifier).save(yes),
        throwsStateError,
      );
      expect(scope.read(telemetryChoicesProvider).value!.any, false);
    },
  );

  test(
    'withdrawal stops in memory before a slow or failed disk write',
    () async {
      final disk = Storage();
      final scope = container(disk);
      addTearDown(scope.dispose);
      await scope.read(telemetryChoicesProvider.future);
      final controller = scope.read(telemetryChoicesProvider.notifier);
      await controller.save(yes);
      disk.wait = Completer<void>();
      disk.fail = true;
      final withdrawal = controller.save(no);
      final failed = expectLater(withdrawal, throwsStateError);
      expect(scope.read(telemetryChoicesProvider).value!.any, false);
      disk.wait!.complete();
      await failed;
      expect(scope.read(telemetryChoicesProvider).value!.any, false);
    },
  );
}
