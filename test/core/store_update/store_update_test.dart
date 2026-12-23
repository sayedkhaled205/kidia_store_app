import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/store_update/store_update.dart';
import 'package:mobishop_store_app/core/store_update/store_update_gate.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('app.woomobile/store_update'),
          (call) async => call.method == 'installedBuild'
              ? 'ios:com.shop.ios:1.0.0:453'
              : null,
        );
  });
  final play = <String, dynamic>{
    'available': true,
    'package': 'com.shop.app',
    'installed': 453,
    'offered': 454,
  };
  final store = <String, dynamic>{
    'bundleId': 'com.shop.ios',
    'version': '1.0.9',
    'region': 'EGY',
    'os': '16.2',
  };
  final item = <String, dynamic>{
    'bundleId': 'com.shop.ios',
    'version': '1.0.10',
    'minimumOsVersion': '15.0',
    'currentVersionReleaseDate': '2020-05-31T00:00:00Z',
    'trackId': 12345,
    'wrapperType': 'software',
    'trackViewUrl': 'https://not-a-store.example',
  };
  StoreCheck? apple([
    Map<String, dynamic> changes = const {},
    Map<String, dynamic> local = const {},
  ]) => StoreUpdate.appStore(
    {...store, ...local},
    {
      'resultCount': 1,
      'results': [
        {...item, ...changes},
      ],
    },
  );

  test(
    'Google Play must confirm an offer for a higher installed version code',
    () {
      expect(
        StoreUpdate.googlePlay(play)?.url.toString(),
        'https://play.google.com/store/apps/details?id=com.shop.app',
      );
      for (final fields in [
        {'offered': 453},
        {'offered': 452},
        {'available': false},
        {'available': null},
        {'package': 'com.app?id=fake'},
        {'installed': null},
      ]) {
        expect(StoreUpdate.googlePlay({...play, ...fields})?.url, isNull);
      }
    },
  );
  test(
    'App Store verifies numeric version, app identity and account storefront',
    () {
      expect(apple()?.url.toString(), 'https://apps.apple.com/eg/app/id12345');
      expect(
        apple({}, {'region': 'SAU'})?.url.toString(),
        'https://apps.apple.com/sa/app/id12345',
      );
      expect(apple({}, {'region': 'ZZZ'}), isNull);
      expect(apple({'version': '1.0.2'})?.url, isNull);
      expect(apple({'version': '1.0.9'})?.url, isNull);
      expect(apple({'version': '1.1.0'}, {'version': '1.1'})?.url, isNull);
      expect(apple({'version': '1.0.1'}, {'version': '1.0.2'})?.url, isNull);
    },
  );
  test('No popup on missing, future, incompatible or mismatched records', () {
    for (final patch in <Map<String, dynamic>>[
      {'currentVersionReleaseDate': '2999-01-01T00:00:00Z'},
      {'currentVersionReleaseDate': null},
      {'minimumOsVersion': '16.2.1'},
      {'trackId': 0},
      {'bundleId': 'com.another.app'},
      {'wrapperType': 'music'},
      {'version': '1.2.beta'},
      {'minimumOsVersion': null},
      {'version': '1.0.10.3'},
    ]) {
      expect(apple(patch)?.url, isNull);
    }
    expect(
      StoreUpdate.appStore(store, {'resultCount': 0, 'results': []})?.url,
      isNull,
    );
    expect(
      StoreUpdate.appStore(store, {
        'resultCount': 2,
        'results': [item, item],
      })?.url,
      isNull,
    );
  });

  final current = const StoreCheck.current();
  final update = StoreCheck.available(
    Uri.parse('https://apps.apple.com/eg/app/id12345'),
  );
  var taps = 0;
  final nav = GlobalKey<NavigatorState>();
  Widget host(
    Future<StoreCheck?> Function() check,
    Future<bool> Function(Uri) open, {
    String lang = 'en',
    double scale = 1,
  }) {
    return MaterialApp(
      navigatorKey: nav,
      locale: Locale(lang),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: StoreUpdateGate(check: check, open: open, child: child!),
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: TextButton(onPressed: () => taps++, child: const Text('Shop')),
        ),
      ),
    );
  }

  Future<void> resume(WidgetTester t) async {
    t.binding.handleAppLifecycleStateChanged(ui.AppLifecycleState.paused);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(ui.AppLifecycleState.resumed);
    await t.pumpAndSettle();
  }

  testWidgets(
    'Only a confirmed update blocks the app, including back, deep links and return from store',
    (t) async {
      taps = 0;
      StoreCheck? next = current;
      final opened = <Uri>[];
      await t.pumpWidget(
        host(() async => next, (uri) async {
          opened.add(uri);
          return true;
        }),
      );
      await t.pumpAndSettle();
      expect(find.text('Update now'), findsNothing);
      await t.tap(find.text('Shop'));
      expect(taps, 1);
      next = update;
      await resume(t);
      expect(find.text('Update now'), findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);
      await t.tapAt(t.getCenter(find.text('Shop')));
      await t.tapAt(const Offset(6, 6));
      expect(taps, 1);
      unawaited(
        nav.currentState!.push<void>(
          MaterialPageRoute(
            builder: (_) => const Scaffold(body: Text('Product')),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Update now').hitTestable(), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.text('Update now'));
      await t.pumpAndSettle();
      expect(opened, [update.url]);
      await resume(t);
      expect(find.text('Update now'), findsOneWidget);
      next = null;
      await resume(t);
      expect(find.text('Update now'), findsOneWidget);
      next = current;
      await resume(t);
      expect(find.text('Update now'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('No false gate when the store check fails or times out', (
    t,
  ) async {
    var calls = 0;
    final late = Completer<StoreCheck?>();
    await t.pumpWidget(
      host(() async {
        if (calls++ == 0) throw const FormatException();
        return late.future;
      }, (_) async => false),
    );
    await t.pumpAndSettle();
    expect(find.text('Update now'), findsNothing);
    await resume(t);
    await t.pump(const Duration(seconds: 9));
    late.complete(update);
    await t.pumpAndSettle();
    expect(find.text('Update now'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
    'Arabic, narrow screen, large text, one button with retry on launch failure',
    (t) async {
      await t.binding.setSurfaceSize(const Size(320, 480));
      addTearDown(() => t.binding.setSurfaceSize(null));
      int count = 0;
      await t.pumpWidget(
        host(
          () async => update,
          (_) async {
            count++;
            return false;
          },
          lang: 'ar',
          scale: 1.5,
        ),
      );
      await t.pumpAndSettle();
      final button = find.text('تحديث الآن');
      expect(button, findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.text('لاحقًا'), findsNothing);
      for (var i = 0; i < 2; i++) {
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        await t.tap(button);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.text('تعذّر فتح المتجر. حاول تاني.'), findsOneWidget);
      }
      expect(count, 2);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Confirmed update survives offline restart until update or withdrawal',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      var installed = 'ios:com.shop.ios:1.0.0:453';
      const channel = MethodChannel('app.woomobile/store_update');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'installedBuild' ? installed : null,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      StoreCheck? next = update;
      Future<void> restart() async {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(host(() async => next, (_) async => true));
        await t.pumpAndSettle();
      }

      await restart();
      expect(find.text('Update now'), findsOneWidget);
      next = null;
      await restart();
      expect(find.text('Update now'), findsOneWidget);
      next = current;
      await resume(t);
      next = null;
      await restart();
      expect(find.text('Update now'), findsNothing);
      next = update;
      await resume(t);
      expect(find.text('Update now'), findsOneWidget);
      installed = 'ios:com.shop.ios:1.0.1:455';
      next = null;
      await restart();
      expect(find.text('Update now'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Foreground timer checks again for a newly released version', (
    t,
  ) async {
    int calls = 0;
    t.binding.handleAppLifecycleStateChanged(ui.AppLifecycleState.resumed);
    await t.pumpWidget(
      host(() async => calls++ == 0 ? current : update, (_) async => true),
    );
    await t.pumpAndSettle();
    expect(find.text('Update now'), findsNothing);
    await t.pump(const Duration(minutes: 10));
    await t.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Update now'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
