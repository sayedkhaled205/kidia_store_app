// Native plugin registration and named Auth must work without bundled Firebase
// configuration. Synthetic app IDs only; no sign-in or measurement is sent.
import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_performance/firebase_performance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_policy.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_runtime.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_sdk.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'unconfigured native launch preserves named Auth and disables measurement',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('Native fixture'))),
      );
      final sink = NativeTelemetrySink();
      expect(
        (await sink.configure(
          const TelemetryRuntime(),
          const TelemetryChoices(),
          isCurrent: () => true,
        )).any,
        false,
      );
      expect(
        Firebase.apps.where((app) => app.name == defaultFirebaseAppName),
        isEmpty,
      );
      final options = FirebaseOptions(
        apiKey: 'AIzaSyAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
        appId: Platform.isIOS
            ? '1:123456789:ios:abcdef1234567890'
            : '1:123456789:android:abcdef1234567890',
        messagingSenderId: '123456789',
        projectId: 'measurement-fixture',
        iosBundleId: 'com.example.mobishopStoreApp',
      );
      final authApp = await Firebase.initializeApp(
        name: 'measurement-auth-fixture',
        options: options,
      );
      final auth = FirebaseAuth.instanceFor(app: authApp);
      expect(auth.currentUser, isNull);
      expect(
        Firebase.apps.where((app) => app.name == defaultFirebaseAppName),
        isEmpty,
      );
      final pushApp = await Firebase.initializeApp(options: options);
      expect(pushApp.name, defaultFirebaseAppName);
      expect(auth.app.name, 'measurement-auth-fixture');
      expect(
        (await sink.configure(
          const TelemetryRuntime(),
          const TelemetryChoices(),
          isCurrent: () => true,
        )).any,
        false,
      );
      expect(
        FirebaseCrashlytics.instance.isCrashlyticsCollectionEnabled,
        false,
      );
      expect(
        await FirebasePerformance.instance.isPerformanceCollectionEnabled(),
        false,
      );
      expect(auth.currentUser, isNull);
      await authApp.delete();
      expect(tester.takeException(), isNull);
    },
  );
}
