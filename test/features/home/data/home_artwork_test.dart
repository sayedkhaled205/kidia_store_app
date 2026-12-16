import 'dart:async';
import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/network/launch_cover_service.dart';
import 'package:mobishop_store_app/features/home/data/home_image_prefetch.dart';

const webp = 'UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA';
const url = 'https://store.example/wp-content/uploads/banner.webp';
final now = DateTime.utc(2026, 12, 14);
final fileName = '${'a' * 64}.webp';

class _Bundle extends CachingAssetBundle {
  String file = fileName;
  DateTime deadline = now.add(const Duration(minutes: 4));
  bool missing = false;
  String cover = 'https://store.example/wp-content/uploads/one.jpg';
  int images = 0;
  final loads = <String>[];
  String? otherCover;
  Completer<void>? hold;
  @override
  Future<ByteData> load(String key) async {
    loads.add(key);
    if (key == 'assets/home_artwork/covers.json') {
      return ByteData.sublistView(
        Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              ?otherCover: {
                'file': file,
                'validUntil': deadline.millisecondsSinceEpoch,
              },
              cover: {
                'file': file,
                'validUntil': deadline.millisecondsSinceEpoch,
              },
            }),
          ),
        ),
      );
    }
    if (key == 'assets/home_artwork/manifest.json') {
      return ByteData.sublistView(
        Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              url: {
                'file': file,
                'validUntil': deadline.millisecondsSinceEpoch,
              },
            }),
          ),
        ),
      );
    }
    images++;
    if (hold != null) await hold!.future;
    if (missing || key != 'assets/home_artwork/$file') {
      throw StateError('missing');
    }
    final padded = Uint8List.fromList([0, ...base64Decode(webp), 0]);
    return ByteData.sublistView(padded, 1, padded.length - 1);
  }
}

class _PendingImages implements BaseCacheManager {
  final requested = <String>[];
  final stream = StreamController<FileResponse>.broadcast();
  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool? withProgress = false,
  }) {
    requested.add(url);
    return stream.stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Bundle bundle;
  late HomeArtwork art;
  setUp(() {
    bundle = _Bundle();
    art = HomeArtwork(bundle);
    addTearDown(() {
      HomeArtwork.forget(url);
      HomeArtwork.forget(bundle.cover);
    });
  });
  test('priming reads only the local indexes and reuses both loads', () async {
    final fresh = _Bundle();
    HomeArtwork.primeManifests(fresh);
    final indexes = [
      'assets/home_artwork/manifest.json',
      'assets/home_artwork/covers.json',
    ];
    expect(fresh.loads, indexes);
    await Future.wait(indexes.map((file) => fresh.loadString(file)));
    expect(fresh.loads, indexes);
    expect(fresh.images, 0);
  });
  test('packaged artwork uses the same bytes and absolute deadline', () async {
    expect(await art.seed(url), isTrue);
    expect(HomeArtwork.lookup(url, now: now)?.bytes, base64Decode(webp));
    expect(HomeArtwork.lookup(url, now: bundle.deadline), isNull);
  });
  testWidgets('a static image starts decoding before its widget is mounted', (
    tester,
  ) async {
    bundle.deadline = DateTime.now().add(const Duration(hours: 1));
    expect(await art.seed(url), isTrue);
    final image = HomeArtwork.lookup(url)!;
    expect(imageCache.statusForKey(image).tracked, isTrue);
    await tester.pumpWidget(MaterialApp(home: AppNetworkImage(imageUrl: url)));
    expect(find.image(image), findsOneWidget);
    expect(bundle.images, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  for (final quickLink in [false, true]) {
    testWidgets(
      'preload and display share the same resized key (quick link = $quickLink)',
      (tester) async {
        tester.view.physicalSize = const Size(720, 1560);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        bundle.deadline = DateTime.now().add(const Duration(hours: 1));
        final assets = HomeArtwork(bundle, quickLinks: {if (quickLink) url});
        expect(await assets.seed(url), isTrue);
        final image = HomeArtwork.lookup(url)!;
        final warm = HomeArtwork.displayImage(
          url,
          image,
          screenPixels: 720,
          prefetch: true,
        );
        expect((warm as ResizeImage).width, quickLink ? 256 : 720);
        expect(warm.allowUpscaling, isFalse);
        expect(
          imageCache
              .statusForKey(await warm.obtainKey(ImageConfiguration.empty))
              .tracked,
          isTrue,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: AppNetworkImage(
                imageUrl: url,
                width: quickLink ? 96 : null,
                height: quickLink ? 96 : null,
                decodeAtDisplaySize: true,
              ),
            ),
          ),
        );
        expect(find.image(warm), findsOneWidget);
        expect(bundle.images, 1);
        // A bigger use, or rotation to a bigger display, uses original bytes.
        expect(
          HomeArtwork.displayImage(
            url,
            image,
            screenPixels: 720,
            targetPixels: 850,
          ),
          same(image),
        );
        tester.view.physicalSize = const Size(1560, 720);
        await tester.pump();
        expect(find.image(image), findsOneWidget);
        expect(bundle.images, 1);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  for (final expired in [false, true]) {
    testWidgets(
      'a live image uses the matching cover and revalidates only if expired=$expired',
      (tester) async {
        final cache = _PendingImages();
        CachedNetworkImageProvider.defaultCacheManager = cache;
        addTearDown(cache.stream.close);
        bundle.file = '${'e' * 64}.jpg';
        bundle.deadline = DateTime.now().add(Duration(hours: expired ? -1 : 1));
        final covers = HomeArtwork(bundle, covers: true);
        await covers.warmCovers(Uri.parse('https://store.example'));
        Widget card(String active) => MaterialApp(
          home: Scaffold(
            body: SizedBox.square(
              dimension: 120,
              child: AppNetworkImage(
                imageUrl: active,
                decodeAtDisplaySize: true,
              ),
            ),
          ),
        );
        await tester.pumpWidget(card(bundle.cover));
        await tester.pump();
        final image = HomeArtwork.lookup(bundle.cover, placeholder: true)!;
        expect(find.image(image), findsOneWidget);
        expect(cache.requested, expired ? [bundle.cover] : isEmpty);
        // Use distinct revisions so one test cannot inherit a pending image.
        final changed = '${bundle.cover}?new=$expired';
        await tester.pumpWidget(card(changed));
        await tester.pump();
        expect(cache.requested.last, changed);
        expect(find.image(image), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  testWidgets(
    'a pending native refresh keeps only its matching bundled placeholder',
    (tester) async {
      final cache = _PendingImages();
      CachedNetworkImageProvider.defaultCacheManager = cache;
      addTearDown(cache.stream.close);
      bundle.cover = 'https://store.example/wp-content/uploads/one-768x768.jpg';
      bundle.file = '${'f' * 64}.jpg';
      bundle.deadline = DateTime.now().subtract(const Duration(hours: 1));
      await HomeArtwork(
        bundle,
        covers: true,
      ).warmCovers(Uri.parse('https://store.example'));
      final packaged = HomeArtwork.lookup(bundle.cover, placeholder: true)!;
      final live = Completer<LaunchCoverBytes?>();
      HomeArtwork.joinLiveCover(bundle.cover, live.future);
      final pending = HomeArtwork.pending(bundle.cover)!;
      ImageProvider displayed(MemoryImage image) => HomeArtwork.displayImage(
        bundle.cover,
        image,
        screenPixels: tester.view.physicalSize.width,
        targetPixels: 120 * tester.view.devicePixelRatio,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: AppNetworkImage(
              imageUrl: bundle.cover,
              width: 120,
              height: 120,
              decodeAtDisplaySize: true,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.image(displayed(packaged)), findsOneWidget);
      expect(HomeArtwork.lookup(bundle.cover), isNull);
      expect(
        HomeArtwork.lookup('${bundle.cover}?v=2', placeholder: true),
        isNull,
      );
      expect(HomeArtwork.pending(bundle.cover), same(pending));
      expect(cache.requested, isEmpty);
      // In product grids the parent supplies both dimensions. The expired
      // placeholder must still reuse the same warm 448px decoded entry.
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox.square(
              dimension: 120,
              child: AppNetworkImage(
                imageUrl: bundle.cover,
                decodeAtDisplaySize: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final constrained = find.image(displayed(packaged));
      expect(constrained, findsOneWidget);
      final cached = tester.widget<Image>(constrained);
      expect((cached.image as ResizeImage).width, 448);
      expect(cached.filterQuality, FilterQuality.low);
      final bytes = base64Decode(webp);
      final until = DateTime.now().add(const Duration(minutes: 1));
      live.complete((url: bundle.cover, bytes: bytes, validTill: until));
      await tester.pump();
      await tester.pump();
      final fresh = HomeArtwork.lookup(bundle.cover)!;
      expect(fresh.bytes, same(bytes));
      expect(find.image(displayed(fresh)), findsOneWidget);
      expect(find.image(displayed(packaged)), findsNothing);
      expect(HomeArtwork.pending(bundle.cover), isNull);
      expect(cache.requested, isEmpty);
      // Only the packaged placeholder can bridge another refresh. Expired
      // live bytes must never return, even in placeholder mode.
      expect(HomeArtwork.lookup(bundle.cover, now: until), isNull);
      expect(
        HomeArtwork.lookup(bundle.cover, now: until, placeholder: true),
        same(packaged),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  test(
    'the first two local reads overlap and finish before warmup returns',
    () async {
      const other = 'https://store.example/wp-content/uploads/second.jpg';
      bundle.otherCover = other;
      bundle.file = '${'f' * 64}.jpg';
      bundle.hold = Completer<void>();
      addTearDown(() => HomeArtwork.forget(other));
      var ready = false;
      final task = HomeArtwork(bundle, covers: true)
          .warmCovers(Uri.parse('https://store.example'))
          .then((_) {
            ready = true;
          });
      await pumpEventQueue();
      expect(bundle.images, 2);
      expect(ready, isFalse);
      bundle.hold!.complete();
      await task;
      expect(HomeArtwork.lookup(bundle.cover, now: now), isNotNull);
      expect(HomeArtwork.lookup(other, now: now), isNotNull);
    },
  );
  test('an exact URL only loads once until evicted', () async {
    for (final _ in [1, 2]) {
      expect(await art.seed(url), isTrue);
    }
    expect(bundle.images, 1);
    HomeArtwork.forget(url);
    expect(HomeArtwork.lookup(url, now: now), isNull);
    expect(await art.seed(url), isTrue);
    expect(bundle.images, 2);
  });
  test(
    'a packaged cover only populates the cache under its exact URL',
    () async {
      bundle.file = '${'b' * 64}.jpg';
      final covers = HomeArtwork(bundle, covers: true);
      await covers.warmCovers(Uri.parse('https://store.example'));
      expect(HomeArtwork.lookup(bundle.cover, now: now), isNotNull);
      expect(await covers.seed('${bundle.cover}?rev=12'), isFalse);
      expect(
        await covers.seed('https://store.example/wp-content/uploads/two.jpg'),
        isFalse,
      );
      expect(bundle.images, 1);
    },
  );
  test(
    'a different store or non-upload path cannot seed cover artwork',
    () async {
      bundle.file = '${'b' * 64}.jpg';
      for (final wrong in [
        'https://external.example/wp-content/uploads/one.jpg',
        'https://store.example/private/one.jpg',
        'https://store.example/wp-content/uploads/one.jpg?access=1',
      ]) {
        bundle.cover = wrong;
        await HomeArtwork(
          bundle,
          covers: true,
        ).warmCovers(Uri.parse('https://store.example'));
      }
      expect(HomeArtwork.lookup(bundle.cover, now: now), isNull);
      expect(bundle.images, 0);
    },
  );
  test('expired fallback must be revalidated on display', () async {
    bundle.deadline = now.subtract(const Duration(minutes: 1));
    expect(await art.seed(url), isTrue);
    expect(HomeArtwork.lookup(url, now: now), isNull);
    expect(HomeArtwork.lookup(url, now: now, placeholder: true), isNotNull);
  });
  test('published URL change or different store bypasses package', () async {
    expect(await art.seed('$url?v=2'), isFalse);
    expect(await art.seed(url.replaceAll('store.', 'other.')), isFalse);
    expect(bundle.images, 0);
  });
  test('a missing file permits the normal network download', () async {
    bundle.missing = true;
    expect(await art.seed(url), isFalse);
    expect(HomeArtwork.lookup(url, now: now), isNull);
  });
  test('a malformed manifest cannot load arbitrary assets', () async {
    bundle.file = '../test.webp';
    expect(await art.seed(url), isFalse);
    expect(bundle.images, 0);
  });
}
