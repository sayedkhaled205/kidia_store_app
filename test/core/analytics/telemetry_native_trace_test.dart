import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/analytics/telemetry_sdk.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.woomobile/measurement');
  for (final remainsCurrent in [true, false]) {
    test(
      'native trace releases its handle once; send=$remainsCurrent',
      () async {
        final calls = <MethodCall>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              calls.add(call);
              return call.method == 'traceStart' ? 'fixture-trace' : null;
            });
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null),
        );
        var current = true;
        final stop = await NativeTelemetrySink().startTrace(
          'product_load',
          isCurrent: () => current,
        );
        current = remainsCurrent;
        await stop!();
        await stop();
        expect(calls.map((call) => call.method), ['traceStart', 'traceFinish']);
        expect(calls.last.arguments, {
          'handle': 'fixture-trace',
          'send': remainsCurrent,
        });
      },
    );
  }
}
