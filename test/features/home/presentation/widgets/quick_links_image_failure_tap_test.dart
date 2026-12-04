import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file/memory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/features/home/domain/entities/home_block.dart';
import 'package:mobishop_store_app/features/home/presentation/widgets/home_block_widgets.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';

class _Images implements BaseCacheManager {
  final requests = <String>[];
  final pending = <Completer<FileInfo>>[];
  final file = MemoryFileSystem().file('/image.png');

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool? withProgress = false,
  }) async* {
    requests.add(url);
    final completer = Completer<FileInfo>();
    pending.add(completer);
    yield await completer.future;
  }

  void fail(int index) => pending[index].completeError(
    const SocketException('simulated image failure'),
  );

  void succeed(int index) => pending[index].complete(
    FileInfo(
      file,
      FileSource.Cache,
      DateTime.now().add(const Duration(days: 1)),
      requests[index],
    ),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _flush(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<_Images> _setup(WidgetTester tester) async {
  final cache = _Images();
  final previous = CachedNetworkImageProvider.defaultCacheManager;
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(Colors.blue, BlendMode.src);
  final picture = recorder.endRecording();
  await tester.runAsync(() async {
    final image = await picture.toImage(200, 200);
    cache.file.writeAsBytesSync(
      (await image.toByteData(
        format: ui.ImageByteFormat.png,
      ))!.buffer.asUint8List(),
    );
    image.dispose();
  });
  picture.dispose();
  CachedNetworkImageProvider.defaultCacheManager = cache;
  tester.view.physicalSize = const Size(390, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    for (var i = 0; i < cache.pending.length; i++) {
      if (!cache.pending[i].isCompleted) cache.fail(i);
    }
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    CachedNetworkImageProvider.defaultCacheManager = previous;
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  return cache;
}

Future<void> _mount(
  WidgetTester tester,
  String layout,
  TextDirection direction,
  List<HomeAction> actions, {
  bool actionable = true,
}) async {
  final block = QuickLinksBlock(
    id: 'circles',
    enabled: true,
    title: null,
    subtitle: null,
    layout: layout,
    columns: 4,
    imageShape: 'square',
    itemSize: 112,
    gap: 0,
    showLabels: false,
    labelColor: '#111111',
    labelSize: 13,
    items: List.generate(
      4,
      (index) => QuickLinkItem(
        id: '$index',
        imageUrl: 'https://example.com/circle-$index.png',
        label: 'Category $index',
        subtitle: null,
        action: actionable
            ? HomeAction(type: 'category', value: '$index')
            : null,
      ),
    ),
  );
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Directionality(
            textDirection: direction,
            child: QuickLinksBlockWidget(block: block, onAction: actions.add),
          ),
        ),
      ),
    ),
  );
  await _flush(tester);
}

Finder _image(int index) => find.byWidgetPredicate(
  (widget) =>
      widget is AppNetworkImage &&
      widget.imageUrl.endsWith('circle-$index.png'),
);

void main() {
  setUpAll(() {
    CachedNetworkImageProvider.defaultCacheManager = _Images();
  });
  for (final layout in ['carousel', 'grid']) {
    for (final direction in TextDirection.values) {
      for (final state in ['failed', 'loading', 'loaded']) {
        testWidgets(
          '$layout $direction $state image opens each category on first tap',
          (tester) async {
            final cache = await _setup(tester);
            final actions = <HomeAction>[];
            await _mount(tester, layout, direction, actions);
            expect(cache.requests, hasLength(4));
            if (state != 'loading') {
              for (var i = 0; i < 4; i++) {
                state == 'failed' ? cache.fail(i) : cache.succeed(i);
              }
              await _flush(tester);
            }
            if (state == 'failed') {
              expect(find.byType(AppNetworkImageError), findsNWidgets(4));
              expect(find.byTooltip('Retry image'), findsNothing);
            }
            for (var i = 0; i < 4; i++) {
              await tester.tap(_image(i));
              await tester.pump();
              expect(
                actions.map((action) => action.value).toList(),
                List.generate(i + 1, (index) => '$index'),
              );
            }
            expect(
              cache.requests,
              hasLength(4),
              reason: 'Navigation must not trigger a competing image retry.',
            );
            await tester.pumpWidget(const SizedBox());
            await _flush(tester);
          },
        );
      }
    }
  }

  testWidgets(
    'navigable quick links still recover failed images on foreground',
    (tester) async {
      final cache = await _setup(tester);
      final actions = <HomeAction>[];
      await _mount(tester, 'carousel', TextDirection.ltr, actions);
      for (var i = 0; i < 4; i++) {
        cache.fail(i);
      }
      await _flush(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _flush(tester);
      expect(actions, isEmpty);
      expect(cache.requests, hasLength(8));
      for (var i = 4; i < 8; i++) {
        cache.succeed(i);
      }
      await _flush(tester);
      expect(find.byType(AppNetworkImageError), findsNothing);
      await tester.tap(_image(0));
      expect(actions.single.value, '0');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('image-only quick link retains explicit image retry', (
    tester,
  ) async {
    final cache = await _setup(tester);
    final actions = <HomeAction>[];
    await _mount(
      tester,
      'carousel',
      TextDirection.ltr,
      actions,
      actionable: false,
    );
    for (var i = 0; i < 4; i++) {
      cache.fail(i);
    }
    await _flush(tester);
    await tester.tap(_image(0));
    await _flush(tester);
    expect(actions, isEmpty);
    expect(cache.requests, hasLength(5));
    expect(cache.requests.last, 'https://example.com/circle-0.png');
    cache.succeed(4);
    await _flush(tester);
    await tester.pumpWidget(const SizedBox());
  });
}
