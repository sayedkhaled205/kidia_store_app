import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import 'telemetry_policy.dart';

final telemetryPreferencesProvider = Provider<Future<SharedPreferences>>(
  (_) => SharedPreferences.getInstance(),
);
final telemetryChoicesProvider =
    AsyncNotifierProvider<TelemetryChoicesController, TelemetryChoices>(
      TelemetryChoicesController.new,
    );

class TelemetryChoicesController extends AsyncNotifier<TelemetryChoices> {
  String get _key => 'mobishop.telemetry.choices.v1:${AppConfig.apiBaseUrl}';
  Future<void> _writes = Future<void>.value();
  int _revision = 0;
  @override
  Future<TelemetryChoices> build() async {
    if (AppConfig.isCmsPreview) return const TelemetryChoices();
    try {
      final prefs = await ref.watch(telemetryPreferencesProvider);
      final raw = jsonDecode(prefs.getString(_key) ?? '{}');
      return raw is Map<String, dynamic>
          ? TelemetryChoices.fromJson(raw)
          : const TelemetryChoices();
    } catch (_) {
      return const TelemetryChoices();
    }
  }

  Future<void> save(TelemetryChoices choices) {
    final revision = ++_revision;
    // Apply withdrawals immediately; a slow disk write cannot keep sending.
    state = AsyncData(
      (state.value ?? const TelemetryChoices()).intersect(choices),
    );
    final operation = _writes.then((_) async {
      if (AppConfig.isCmsPreview) return;
      final prefs = await ref.read(telemetryPreferencesProvider);
      if (!await prefs.setString(_key, jsonEncode(choices.toJson()))) {
        throw StateError('Could not save privacy choices.');
      }
      if (ref.mounted && revision == _revision) state = AsyncData(choices);
    });
    _writes = operation.catchError((Object _) {});
    return operation;
  }
}
