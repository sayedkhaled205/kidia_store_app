import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file/memory.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/home/data/home_image_prefetch.dart';
import 'package:mobishop_store_app/shared/widgets/common/wordmark_image.dart';

const _logoKey = ValueKey('wordmark');

class _LogoCache implements BaseCacheManager {
  final file = MemoryFileSystem().file('/logo.png');
  final requests = <String>[];
  Completer<void>? pending;
  bool fail = false;

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool? withProgress = false,
  }) async* {
    requests.add(url);
    if (pending != null) await pending!.future;
    if (fail) throw StateError('Refresh failed');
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

const _logoUrl =
    'https://example.com/wp-content/uploads/logo.jpg#wm=0.25,0.25,0.5,0.5,2.5';

class _Bundle extends CachingAssetBundle {
  _Bundle(this.url, this.bytes, this.expiry, this.wait);

  final String url;
  final ByteData bytes;
  final int expiry;
  final Future<void>? wait;

  @override
  Future<ByteData> load(String key) async {
    final file = '${'a' * 64}.jpg';
    if (key == 'assets/home_artwork/manifest.json') {
      final json = jsonEncode({
        url: {'file': file, 'validUntil': expiry},
      });
      return ByteData.sublistView(Uint8List.fromList(utf8.encode(json)));
    }
    if (key != 'assets/home_artwork/$file') throw StateError('Missing asset');
    if (wait != null) await wait;
    return bytes;
  }
}

Future<_Bundle> _bundle(
  WidgetTester tester, {
  String url = _logoUrl,
  bool fresh = false,
  Future<void>? wait,
}) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..drawRect(
      const Rect.fromLTWH(0, 0, 40, 80),
      Paint()..color = const Color(0xffff00ff),
    )
    ..drawRect(
      const Rect.fromLTWH(50, 20, 50, 40),
      Paint()..color = const Color(0x800000ff),
    )
    ..drawRect(
      const Rect.fromLTWH(100, 20, 50, 40),
      Paint()..color = const Color(0xff0000ff),
    );
  final picture = recorder.endRecording();
  final bytes = await tester.runAsync(() async {
    final image = await picture.toImage(200, 80);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!;
  });
  picture.dispose();
  final expiry = fresh
      ? DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch
      : 1;
  addTearDown(() => HomeArtwork.forget(url));
  return _Bundle(url, bytes!, expiry, wait);
}

Future<bool> _seed(WidgetTester tester, {bool fresh = false}) async {
  final bundle = await _bundle(tester, fresh: fresh);
  return HomeArtwork(bundle).seed(bundle.url);
}

Widget _header([String url = _logoUrl]) => Directionality(
  textDirection: TextDirection.ltr,
  child: Center(
    child: RepaintBoundary(
      key: const ValueKey('logo pixels'),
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

Future<List<int>> _sample(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('logo pixels')),
  );
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = (await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!.buffer.asUint8List();
    image.dispose();
    // RGBA of the left margin, left half and right half through the center.
    return [
      for (final x in [4, 50, 110]) ...bytes.skip((160 * 28 + x) * 4).take(4),
    ];
  }))!;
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
  testWidgets(
    'expired exact logo keeps crop and alpha until one live refresh',
    (tester) async {
      final cache = await _setup(tester);
      cache.pending = Completer<void>();
      expect(await _seed(tester), isTrue);
      expect(HomeArtwork.lookup(_logoUrl), isNull);
      await _flush(tester);
      await tester.pumpWidget(_header());
      expect(_painted(), findsOneWidget);
      await _flush(tester);
      expect(await _sample(tester), [
        0,
        0,
        0,
        0,
        0,
        0,
        128,
        128,
        0,
        0,
        255,
        255,
      ]);
      expect(cache.requests, [_logoUrl]);
      cache.pending!.complete();
      await _flush(tester);
      expect(await _sample(tester), [
        0,
        0,
        0,
        0,
        244,
        67,
        54,
        255,
        244,
        67,
        54,
        255,
      ]);
      await tester.pumpWidget(_header());
      await _flush(tester);
      expect(cache.requests, [_logoUrl]);
      expect(HomeArtwork.lookup(_logoUrl), isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('fresh packaged logo needs no refresh', (tester) async {
    final cache = await _setup(tester);
    expect(await _seed(tester, fresh: true), isTrue);
    await tester.pumpWidget(_header());
    await _flush(tester);
    expect(await _sample(tester), [0, 0, 0, 0, 0, 0, 128, 128, 0, 0, 255, 255]);
    expect(cache.requests, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('different crop or origin never reuses expired artwork', (
    tester,
  ) async {
    final cache = await _setup(tester);
    cache.pending = Completer<void>();
    expect(await _seed(tester), isTrue);
    await tester.pumpWidget(_header());
    await _flush(tester);
    expect(_painted(), findsOneWidget);
    final changed = _logoUrl.replaceFirst('0.25,', '0.20,');
    final other = _logoUrl.replaceFirst('example.com', 'other.example');
    for (final url in [changed, other]) {
      await tester.pumpWidget(_header(url));
      await _flush(tester);
      expect(_painted(), findsNothing);
    }
    cache.pending!.complete();
    await _flush(tester);
    expect(cache.requests, [_logoUrl, changed, other]);
    expect(_painted(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'waiting for an asset from another store hides prior pixels immediately',
    (tester) async {
      final cache = await _setup(tester);
      cache.pending = Completer<void>();
      expect(await _seed(tester), isTrue);
      await tester.pumpWidget(_header());
      await _flush(tester);
      expect(_painted(), findsOneWidget);
      final hold = Completer<void>();
      final other = _logoUrl.replaceFirst('example.com', 'new.example');
      final bundle = await _bundle(
        tester,
        url: other,
        fresh: true,
        wait: hold.future,
      );
      final ready = HomeArtwork(bundle).seed(other);
      await tester.pumpWidget(_header(other));
      expect(_painted(), findsNothing);
      cache.pending!.complete();
      await _flush(tester);
      expect(_painted(), findsNothing);
      hold.complete();
      expect(await ready, isTrue);
      await _flush(tester);
      expect(await _sample(tester), [
        0,
        0,
        0,
        0,
        0,
        0,
        128,
        128,
        0,
        0,
        255,
        255,
      ]);
      expect(cache.requests, [_logoUrl]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('removed wordmark remains hidden if the refresh completes late', (
    tester,
  ) async {
    final cache = await _setup(tester);
    cache.pending = Completer<void>();
    expect(await _seed(tester), isTrue);
    await tester.pumpWidget(_header());
    await _flush(tester);
    expect(_painted(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    cache.pending!.complete();
    await _flush(tester);
    expect(_painted(), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'failed refresh removes expired logo and uses merchant fallback',
    (tester) async {
      final cache = await _setup(tester);
      cache.pending = Completer<void>();
      cache.fail = true;
      expect(await _seed(tester), isTrue);
      await tester.pumpWidget(_header());
      await _flush(tester);
      expect(_painted(), findsOneWidget);
      cache.pending!.complete();
      await _flush(tester);
      expect(cache.requests, [_logoUrl]);
      expect(find.text('Fallback'), findsOneWidget);
      expect(_painted(), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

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
