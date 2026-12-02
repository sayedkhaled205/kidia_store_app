import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_performance/firebase_performance.dart';
import 'package:flutter/services.dart';
import '../firebase/default_firebase.dart';
import 'telemetry_identity.dart';
import 'telemetry_policy.dart';
import 'telemetry_runtime.dart';
import 'telemetry_service.dart';

class NativeTelemetrySink implements TelemetrySink {
  static const _meta = MethodChannel('app.woomobile/measurement');
  Future<void> _attempt(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      /* Attempt each disable independently. */
    }
  }

  Future<void> _disable() async {
    // Native options can initialize Firebase before this Dart sink exists.
    // Always attempt each disable, including a cold launch with no remote config.
    await _attempt(
      () => FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(false),
    );
    await _attempt(
      () => FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(false),
    );
    await _attempt(
      () => FirebasePerformance.instance.setPerformanceCollectionEnabled(false),
    );
    await _attempt(
      () => _meta.invokeMethod<void>('configure', {
        'enabled': false,
        'app_id': '',
      }),
    );
  }

  @override
  Future<TelemetryChoices> configure(
    TelemetryRuntime runtime,
    TelemetryChoices choices, {
    required bool Function() isCurrent,
  }) async {
    await _disable();
    if (!isCurrent()) return const TelemetryChoices();
    var analytics = false,
        crashes = false,
        performance = false,
        advertising = false;
    var verified = false;
    if (runtime.firebase != null &&
        matchesTelemetryIdentity(runtime.firebase!)) {
      try {
        await ensureDefaultFirebase(runtime.firebase!);
        verified = true;
      } catch (_) {
        /* Preserve the previous destination for disabling. */
      }
    }
    if (verified && isCurrent()) {
      try {
        await FirebaseAnalytics.instance.setConsent(
          analyticsStorageConsentGranted: choices.analytics,
          adStorageConsentGranted: false,
          adUserDataConsentGranted: false,
          adPersonalizationSignalsConsentGranted: false,
        );
        if (isCurrent()) {
          await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(
            choices.analytics,
          );
          analytics = choices.analytics;
        }
      } catch (_) {
        await _attempt(
          () => FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(false),
        );
      }
      try {
        // Keep automatic upload disabled. A previous crash is sent only when
        // this launch has rechecked the merchant setting and device choice.
        await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
          false,
        );
        if (!isCurrent()) return const TelemetryChoices();
        if (choices.crashes) {
          await FirebaseCrashlytics.instance.sendUnsentReports();
        } else {
          await FirebaseCrashlytics.instance.deleteUnsentReports();
        }
        crashes = isCurrent() && choices.crashes;
      } catch (_) {
        /* Fail closed for this provider. */
      }
      try {
        if (isCurrent()) {
          await FirebasePerformance.instance.setPerformanceCollectionEnabled(
            choices.performance,
          );
          performance = choices.performance;
        }
      } catch (_) {
        await _attempt(
          () => FirebasePerformance.instance.setPerformanceCollectionEnabled(
            false,
          ),
        );
      }
    }
    try {
      if (isCurrent()) {
        advertising =
            await _meta.invokeMethod<bool>('configure', {
              'enabled': choices.advertising,
              'app_id': runtime.metaAppId,
            }) ==
            true;
      }
    } catch (_) {
      /* Absent native bridge means unsupported, not connected. */
    }
    if (!isCurrent()) {
      await _disable();
      return const TelemetryChoices();
    }
    return TelemetryChoices(
      analytics: analytics,
      advertising: advertising,
      crashes: crashes,
      performance: performance,
    );
  }

  static Future<bool> requestAdvertisingPermission() async {
    try {
      return await _meta.invokeMethod<bool>('requestPermission') == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> event(String provider, CommerceTelemetryEvent event) async {
    if (!event.valid) return;
    if (provider == 'analytics') {
      await FirebaseAnalytics.instance.logEvent(
        name: event.name,
        parameters: {
          'currency': event.currency,
          'value': event.value,
          if (event.transactionId != null)
            'transaction_id': event.transactionId!,
        },
        items: event.items
            .map(
              (item) => AnalyticsEventItem(
                itemId: item.id,
                price: item.price,
                quantity: item.quantity,
              ),
            )
            .toList(),
      );
    } else if (provider == 'meta') {
      await _meta.invokeMethod<void>('event', {
        'name': event.name,
        'currency': event.currency,
        'value': event.value,
        'items': event.items.map((i) => i.toJson()).toList(),
        if (event.transactionId != null) 'transaction_id': event.transactionId,
      });
    }
  }

  @override
  Future<void> error(
    Object error,
    StackTrace stack, {
    required bool fatal,
    required bool Function() isCurrent,
  }) async {
    if (!isCurrent()) return;
    // Raw exception messages often contain response bodies, emails or URLs.
    // Report a bounded category and source frames only, never those messages.
    final category = error.runtimeType.toString().replaceAll(
      RegExp(r'[^A-Za-z0-9_]'),
      '',
    );
    final frames = stack
        .toString()
        .split('\n')
        .where(
          (line) =>
              line.contains('package:mobishop_store_app/') &&
              !line.contains('http'),
        )
        .take(32)
        .join('\n');
    await FirebaseCrashlytics.instance.recordError(
      category.length <= 80 ? category : 'AppError',
      StackTrace.fromString(frames),
      fatal: fatal,
      printDetails: false,
    );
    if (isCurrent()) {
      await FirebaseCrashlytics.instance.sendUnsentReports();
    }
  }

  @override
  Future<Future<void> Function()?> startTrace(
    String name, {
    required bool Function() isCurrent,
  }) async {
    if (!isCurrent()) return null;
    final handle = await _meta.invokeMethod<String>('traceStart', {
      'name': name,
    });
    if (handle == null) return null;
    var finished = false;
    return () async {
      if (finished) return;
      finished = true;
      await _meta.invokeMethod<void>('traceFinish', {
        'handle': handle,
        'send': isCurrent(),
      });
    };
  }
}
