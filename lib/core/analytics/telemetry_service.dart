import 'dart:async';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import 'telemetry_policy.dart';
import 'telemetry_runtime.dart';
import 'telemetry_sdk.dart';

abstract interface class TelemetrySink {
  Future<TelemetryChoices> configure(
    TelemetryRuntime runtime,
    TelemetryChoices choices, {
    required bool Function() isCurrent,
  });
  Future<void> event(String provider, CommerceTelemetryEvent event);
  Future<void> error(
    Object error,
    StackTrace stack, {
    required bool fatal,
    required bool Function() isCurrent,
  });
  Future<Future<void> Function()?> startTrace(
    String name, {
    required bool Function() isCurrent,
  });
}

final telemetryServiceProvider = Provider<TelemetryService>((ref) {
  final service = TelemetryService(
    sink: NativeTelemetrySink(),
    store: AppConfig.apiBaseUrl,
  );
  ref.onDispose(service.dispose);
  return service;
});

class TelemetryService {
  TelemetryService({
    required this._sink,
    required String store,
    this._preferences,
  }) : _scope = sha256.convert(utf8.encode(store)).toString();
  final TelemetrySink _sink;
  final String _scope;
  Future<SharedPreferences>? _preferences;
  TelemetryChoices _effective = const TelemetryChoices();
  Future<void> _configuration = Future<void>.value();
  Future<void> _events = Future<void>.value();
  int _revision = 0;
  bool _disposed = false;

  Future<void> configure(TelemetryRuntime runtime, TelemetryChoices choices) {
    final revision = ++_revision;
    _effective = const TelemetryChoices();
    final operation = _configuration.then((_) async {
      if (_disposed || revision != _revision) return;
      try {
        final effective = await _sink.configure(
          runtime,
          choices.intersect(runtime.available),
          isCurrent: () => !_disposed && revision == _revision,
        );
        if (!_disposed && revision == _revision) _effective = effective;
      } catch (_) {
        /* Optional measurement cannot prevent application startup. */
      }
    });
    _configuration = operation.catchError((Object _) {});
    return operation;
  }

  void track(CommerceTelemetryEvent? event) {
    if (_disposed || event == null || !event.valid) return;
    // Capture permission at the event, never replay an earlier action on opt-in.
    final allowed = _effective;
    final revision = _revision;
    final operation = _events.then((_) async {
      if (_disposed || revision != _revision) return;
      for (final provider in ['analytics', 'meta']) {
        final enabled = provider == 'analytics'
            ? allowed.analytics && _effective.analytics
            : allowed.advertising && _effective.advertising;
        if (!enabled) continue;
        try {
          if (event.name == 'purchase') {
            // Disabled measurement never opens device storage. A storage
            // failure is contained in this optional purchase operation.
            final prefs = await (_preferences ??=
                SharedPreferences.getInstance());
            if (_disposed || revision != _revision) return;
            final key = 'mobishop.telemetry.purchase.v1:$_scope:$provider';
            final purchases = prefs.getStringList(key) ?? <String>[];
            final id = sha256
                .convert(utf8.encode(event.transactionId!))
                .toString();
            if (purchases.contains(id)) continue;
            // At-most-once after local acknowledgement: don't retry ambiguous
            // SDK delivery and inflate revenue. No order payload is persisted.
            if (!await prefs.setStringList(key, [...purchases, id])) continue;
          }
          if (_disposed || revision != _revision) return;
          await _sink.event(provider, event);
        } catch (_) {
          /* Provider failure does not affect cart or payment. */
        }
      }
    });
    _events = operation.catchError((Object _) {});
  }

  Future<void> drain() => _events;
  void recordError(Object error, StackTrace stack, {bool fatal = false}) {
    final revision = _revision;
    if (!_disposed && _effective.crashes) {
      unawaited(
        _sink
            .error(
              error,
              stack,
              fatal: fatal,
              isCurrent: () =>
                  !_disposed && _effective.crashes && revision == _revision,
            )
            .catchError((Object _) {}),
      );
    }
  }

  void Function() startDuration(String name) {
    if (!_disposed &&
        _effective.performance &&
        const {'product_load', 'catalog_load'}.contains(name)) {
      final revision = _revision;
      final pending = _sink
          .startTrace(
            name,
            isCurrent: () =>
                !_disposed && _effective.performance && revision == _revision,
          )
          .catchError((Object _) => null);
      var finished = false;
      return () {
        if (finished) return;
        finished = true;
        unawaited(
          pending
              .then((stop) async {
                await stop?.call();
              })
              .catchError((Object _) {}),
        );
      };
    }
    return () {};
  }

  void dispose() {
    _disposed = true;
    _revision++;
    _effective = const TelemetryChoices();
    unawaited(
      _configuration
          .then(
            (_) => _sink.configure(
              const TelemetryRuntime(),
              const TelemetryChoices(),
              isCurrent: () => true,
            ),
          )
          .then<void>((_) {})
          .catchError((Object _) {}),
    );
  }
}
