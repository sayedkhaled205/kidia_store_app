import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_policy.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_preferences.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_preferences_screen.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_runtime.dart';

void main() {
  for (final language in ['en', 'ar']) {
    testWidgets(
      'privacy choices stay optional and fit a narrow $language screen',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final scope = ProviderContainer(
          overrides: [
            telemetryRuntimeProvider.overrideWith(
              (_) async => const TelemetryRuntime(
                available: TelemetryChoices(
                  analytics: true,
                  advertising: true,
                  crashes: true,
                  performance: true,
                ),
              ),
            ),
          ],
        );
        addTearDown(scope.dispose);
        const channel = MethodChannel('app.woomobile/measurement');
        var permissionRequests = 0;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (call) async {
            if (call.method == 'requestPermission') permissionRequests++;
            return false;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          ),
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: scope,
            child: MaterialApp(
              locale: Locale(language),
              supportedLocales: const [Locale('en'), Locale('ar')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: const TelemetryPreferencesScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(scope.read(telemetryChoicesProvider).value!.any, false);
        expect(permissionRequests, 0);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('telemetry-analytics')));
        await tester.pumpAndSettle();
        expect(scope.read(telemetryChoicesProvider).value!.analytics, true);
        await tester.tap(find.byKey(const Key('telemetry-analytics')));
        await tester.pumpAndSettle();
        expect(scope.read(telemetryChoicesProvider).value!.analytics, false);
        await tester.ensureVisible(
          find.byKey(const Key('telemetry-advertising')),
        );
        await tester.tap(find.byKey(const Key('telemetry-advertising')));
        await tester.pumpAndSettle();
        expect(permissionRequests, 1);
        expect(scope.read(telemetryChoicesProvider).value!.advertising, false);
        expect(find.byType(SnackBar), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
