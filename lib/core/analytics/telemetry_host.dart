import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show FlutterExceptionHandler;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'telemetry_policy.dart';
import 'telemetry_preferences.dart';
import 'telemetry_runtime.dart';
import 'telemetry_service.dart';

class TelemetryHost extends ConsumerStatefulWidget {
  const TelemetryHost({required this.child, super.key});
  final Widget child;
  @override
  ConsumerState<TelemetryHost> createState() => _TelemetryHostState();
}

class _TelemetryHostState extends ConsumerState<TelemetryHost>
    with WidgetsBindingObserver {
  FlutterExceptionHandler? _previousFlutter;
  bool Function(Object, StackTrace)? _previousPlatform;
  late FlutterExceptionHandler _flutterHandler;
  late bool Function(Object, StackTrace) _platformHandler;
  DateTime _lastRefresh = DateTime.now();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final service = ref.read(telemetryServiceProvider);
    _previousFlutter = FlutterError.onError;
    _previousPlatform = PlatformDispatcher.instance.onError;
    _flutterHandler = (details) {
      _previousFlutter?.call(details);
      service.recordError(details.exception, details.stack ?? StackTrace.empty);
    };
    _platformHandler = (error, stack) {
      service.recordError(error, stack, fatal: true);
      return _previousPlatform?.call(error, stack) ?? false;
    };
    FlutterError.onError = _flutterHandler;
    PlatformDispatcher.instance.onError = _platformHandler;
    ref.listenManual(
      telemetryRuntimeProvider,
      (_, _) => _update(),
      fireImmediately: true,
    );
    ref.listenManual(
      telemetryChoicesProvider,
      (_, _) => _update(),
      fireImmediately: true,
    );
  }

  void _update() {
    final choices = ref.read(telemetryChoicesProvider).asData?.value;
    ref
        .read(telemetryServiceProvider)
        .configure(
          // Pending device storage is not a withdrawal. Disable collection,
          // but don't decide whether to send/delete previous crash reports yet.
          choices == null
              ? const TelemetryRuntime()
              : ref.read(telemetryRuntimeProvider).asData?.value ??
                    const TelemetryRuntime(),
          choices ?? const TelemetryChoices(),
        );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        DateTime.now().difference(_lastRefresh).inMinutes >= 5) {
      _lastRefresh = DateTime.now();
      ref.invalidate(telemetryRuntimeProvider);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (identical(FlutterError.onError, _flutterHandler)) {
      FlutterError.onError = _previousFlutter;
    }
    if (identical(PlatformDispatcher.instance.onError, _platformHandler)) {
      PlatformDispatcher.instance.onError = _previousPlatform;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
