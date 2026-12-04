import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file/memory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/shared/widgets/common/wordmark_image.dart';

const _logoKey = ValueKey('wordmark');

class _LogoCache implements BaseCacheManager {
  final file = MemoryFileSystem().file('/logo.png');
  final requests = <String>[];
  Completer<void>? pending;

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool? withProgress = false,
  }) async* {
    requests.add(url);
    if (pending != null) await pending!.future;
    yield FileInfo(
      file,
      FileSource.Cache,
      DateTime.now().add(const Duration(days: 1)),
      url,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _flush(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<_LogoCache> _setup(WidgetTester tester) async {
  final cache = _LogoCache();
  final old = CachedNetworkImageProvider.defaultCacheManager;
  final recorder = ui.PictureRecorder();
  Canvas(
    recorder,
  ).drawRect(const Rect.fromLTWH(20, 15, 160, 50), Paint()..color = Colors.red);
  final picture = recorder.endRecording();
  await tester.runAsync(() async {
    final image = await picture.toImage(200, 80);
    cache.file.writeAsBytesSync(
      (await image.toByteData(
        format: ui.ImageByteFormat.png,
      ))!.buffer.asUint8List(),
    );
    image.dispose();
  });
  picture.dispose();
  CachedNetworkImageProvider.defaultCacheManager = cache;
  addTearDown(() {
    if (cache.pending != null && !cache.pending!.isCompleted) {
      cache.pending!.complete();
    }
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    CachedNetworkImageProvider.defaultCacheManager = old;
  });
  return cache;
}

Widget _app({
  double dpr = 2,
  double inset = 0,
  TextDirection direction = TextDirection.ltr,
  Brightness brightness = Brightness.light,
  String url = 'https://example.com/logo.png',
}) => MaterialApp(
  theme: ThemeData(brightness: brightness),
  home: MediaQuery(
    data: MediaQueryData(
      size: const Size(390, 844),
      devicePixelRatio: dpr,
      viewInsets: EdgeInsets.only(bottom: inset),
    ),
    child: Directionality(
      textDirection: direction,
      child: WordmarkImage(
        key: _logoKey,
        url: url,
        width: 160,
        height: 56,
        fallback: const Text('Fallback'),
      ),
    ),
  ),
);

Finder _painted() => find.descendant(
  of: find.byKey(_logoKey),
  matching: find.byType(CustomPaint),
);

void main() {
  setUpAll(() {
    CachedNetworkImageProvider.defaultCacheManager = _LogoCache();
  });
  for (final entry in <String, Widget Function()>{
    'same values': () => _app(),
    'DPR': () => _app(dpr: 3),
    'direction': () => _app(direction: TextDirection.rtl),
    'keyboard': () => _app(inset: 280),
    'theme': () => _app(brightness: Brightness.dark),
  }.entries) {
    testWidgets(
      'same logo remains painted in first frame after ${entry.key} changes',
      (tester) async {
        final cache = await _setup(tester);
        await tester.pumpWidget(_app());
        await _flush(tester);
        expect(_painted(), findsOneWidget);
        final beforeState = tester.state(find.byKey(_logoKey));
        await tester.pumpWidget(entry.value());
        expect(tester.state(find.byKey(_logoKey)), same(beforeState));
        expect(
          _painted(),
          findsOneWidget,
          reason: 'Do not blank an unchanged, already decoded logo.',
        );
        await _flush(tester);
        expect(cache.requests, ['https://example.com/logo.png']);
        expect(_painted(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('new logo URL replaces the old logo and still decodes', (
    tester,
  ) async {
    final cache = await _setup(tester);
    await tester.pumpWidget(_app());
    await _flush(tester);
    expect(_painted(), findsOneWidget);
    cache.pending = Completer<void>();
    await tester.pumpWidget(_app(url: 'https://example.com/replacement.png'));
    await _flush(tester);
    expect(
      _painted(),
      findsNothing,
      reason: 'Do not show a previous store logo for a different URL.',
    );
    expect(cache.requests, [
      'https://example.com/logo.png',
      'https://example.com/replacement.png',
    ]);
    cache.pending!.complete();
    await _flush(tester);
    expect(_painted(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'dependency changes while loading retain the pending logo listener',
    (tester) async {
      final cache = await _setup(tester);
      cache.pending = Completer<void>();
      await tester.pumpWidget(_app());
      await _flush(tester);
      await tester.pumpWidget(_app(dpr: 3, direction: TextDirection.rtl));
      await _flush(tester);
      expect(cache.requests, ['https://example.com/logo.png']);
      cache.pending!.complete();
      await _flush(tester);
      expect(_painted(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
