import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:mobishop_store_app/core/network/launch_cover_service.dart'
    show LaunchCoverBytes;

/// Warm the existing disk cache while catalog reads are in flight. No decoding
/// or product-image fan-out: rendering and catalog results never await this.
class HomeImagePrefetch {
  HomeImagePrefetch(this.download, {this.concurrency = 4});

  final Future<void> Function(String) download;
  final int concurrency;
  final _queue = Queue<String>();
  final _seen = <String>{};
  var _active = 0;
  var _closed = false;

  void add(Iterable<String> urls) {
    if (_closed) return;
    for (final url in urls) {
      if (_seen.length >= 32) break;
      final uri = Uri.tryParse(url);
      if (uri?.scheme != 'https' || uri!.host.isEmpty || !_seen.add(url)) {
        continue;
      }
      _queue.add(url);
    }
    _pump();
  }

  void _pump() {
    while (!_closed && _active < concurrency && _queue.isNotEmpty) {
      final url = _queue.removeFirst();
      _active++;
      unawaited(
        Future<void>.sync(
          () => download(url),
        ).catchError((Object _) {}).whenComplete(() {
          _active--;
          _pump();
        }),
      );
    }
  }

  void close() {
    _closed = true;
    _queue.clear();
  }
}

/// Warm the leading static content. Once a product section is reached, its
/// visible cards need the same download slots. Later blocks and extra slides
/// then load normally through their widgets instead of racing the first cards.
Iterable<String> staticHomeImageUrls(Map<String, dynamic> home) sync* {
  final blocks = (home['blocks'] as List).cast<Map>().where(
    (block) => block['enabled'] == true,
  );
  // Reserve one of the existing download slots for the first visible hero,
  // even when a row of quick links precedes it. Never look past products.
  Map? firstHero;
  for (final block in blocks) {
    if (block['catalog_query']?['kind'] == 'products') break;
    if (block['type'] != 'hero_slider' || block.containsKey('catalog_query')) {
      continue;
    }
    final items = block['data']['items'] as List;
    if (items.isEmpty) continue;
    firstHero = block;
    yield items.first['image_url'] as String;
    break;
  }
  final laterSlides = <String>[];
  for (final block in blocks) {
    if (block['catalog_query']?['kind'] == 'products') return;
    if (block.containsKey('catalog_query')) continue;
    final data = block['data'] as Map;
    switch (block['type']) {
      case 'hero_slider':
        final items = data['items'] as List;
        if (items.isNotEmpty && !identical(block, firstHero)) {
          yield items.first['image_url'] as String;
        }
        laterSlides.addAll(items.skip(1).map((e) => e['image_url'] as String));
      case 'quick_links':
      case 'category_grid':
      case 'banner_grid':
        for (final item in data['items'] as List) {
          yield item['image_url'] as String;
        }
      case 'image_banner':
        yield data['image_url'] as String;
    }
  }
  yield* laterSlides;
}

/// Warm the image cache, never the catalog. The live catalog still decides
/// which URLs (if any) to display and supplies all prices and availability.
class HomeArtwork {
  HomeArtwork(this.bundle, {this.covers = false, this.quickLinks = const {}});
  final Set<String> quickLinks;
  final bool covers;

  final AssetBundle bundle;
  static const _root = 'assets/home_artwork/';
  static final _staticName = RegExp(r'^[a-f0-9]{64}\.webp$');
  static final _coverName = RegExp(r'^[a-f0-9]{64}\.jpg$');
  late final _files = _readManifest();

  // The root bundle shares the same in-flight loadString futures with
  // _readManifest. Overlap local I/O with design validation. Specific image
  // reads still require the approved design and the existing URL checks.
  static void primeManifests(AssetBundle bundle) {
    for (final name in const ['manifest', 'covers']) {
      bundle.loadString('$_root$name.json').ignore();
    }
  }

  Future<Map<String, dynamic>> _readManifest() async {
    try {
      final manifest = covers ? 'covers' : 'manifest';
      final json = await bundle.loadString('$_root$manifest.json');
      return jsonDecode(json) as Map<String, dynamic>;
    } catch (_) {
      return const {};
    }
  }

  // Only local bytes are considered here. Never make a speculative network
  // call for yesterday's products or populate a card from a bundled record.
  Future<void> warmCovers(Uri store) async {
    if (!covers || store.scheme != 'https') return;
    final files = await _files;
    final pending = <Future<bool>>[];
    for (final url in files.keys.take(2)) {
      final uri = Uri.tryParse(url);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.origin != store.origin ||
          uri.userInfo.isNotEmpty ||
          uri.hasQuery ||
          uri.hasFragment ||
          !uri.path.startsWith('/wp-content/uploads/')) {
        continue;
      }
      pending.add(seed(url));
    }
    await Future.wait(pending);
  }

  // An exact published URL including crop geometry is the cache key.
  Future<void> warmWordmark(Uri store) async {
    if (covers || store.scheme != 'https') return;
    final files = await _files;
    for (final item in files.entries) {
      final uri = Uri.tryParse(item.key);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.origin != store.origin ||
          uri.userInfo.isNotEmpty ||
          uri.hasQuery ||
          !uri.fragment.startsWith('wm=') ||
          !uri.path.startsWith('/wp-content/uploads/')) {
        continue;
      }
      await seed(item.key);
      return;
    }
  }

  // Only the nine small packaged assets are retained. Reads use the same
  // encoded bytes as Flutter's image cache, without starting a database or
  // writing a second copy to disk during the first frame.
  static final _art =
      <String, ({MemoryImage image, int expires, bool quickLink})>{};

  // Only two live covers are eligible. Keep them separate from packaged
  // artwork and never use expired network bytes, even as a placeholder.
  static final _live = <String, ({MemoryImage image, DateTime validTill})>{};

  // The existing AppNetworkImage joins pending(url) and rebuilds on completion.
  // Only the normal download below this call writes to the shared disk cache.
  static void joinLiveCover(String url, Future<LaunchCoverBytes?>? request) {
    if (request == null || _loading.containsKey(url) || _live.length >= 2) {
      return;
    }
    _loading[url] = _acceptLiveCover(url, request);
  }

  static Future<bool> _acceptLiveCover(
    String url,
    Future<LaunchCoverBytes?> request,
  ) async {
    try {
      final cover = await request;
      if (cover == null ||
          cover.url != url ||
          !cover.validTill.isAfter(DateTime.now()) ||
          _live.length >= 2) {
        return false;
      }
      _live[url] = (
        image: MemoryImage(cover.bytes),
        validTill: cover.validTill,
      );
      return true;
    } catch (_) {
      return false;
    } finally {
      _loading.remove(url);
    }
  }

  static MemoryImage? lookup(
    String url, {
    bool placeholder = false,
    DateTime? now,
  }) {
    final live = _live[url];
    if (live != null && live.validTill.isAfter(now ?? DateTime.now())) {
      return live.image;
    }
    final entry = _art[url];
    if (entry == null ||
        (!placeholder &&
            entry.expires <= (now ?? DateTime.now()).millisecondsSinceEpoch)) {
      return null;
    }
    return entry.image;
  }

  static void forget(String url) {
    _live.remove(url);
    _art.remove(url);
  }

  // Join in-flight asset reads before falling back to the network. A new
  // design or missing asset still uses the normal HTTP cache.
  static final _loading = <String, Future<bool>>{};
  static Future<bool>? pending(String url) => _loading[url];

  Future<bool> seed(String url) => _loading.putIfAbsent(
    url,
    () => _load(url).whenComplete(() {
      _loading.remove(url);
    }),
  );

  Future<bool> _load(String url) async {
    try {
      final record = (await _files)[url];
      if (record is! Map || record['validUntil'] is! int) return false;
      final file = record['file'];
      final name = covers || url.contains('#wm=') ? _coverName : _staticName;
      if (file is! String || !name.hasMatch(file)) return false;
      if (_art.containsKey(url)) return true;
      if (_art.length >= 9) return false;
      final raw = await bundle.load('$_root$file');
      if (raw.lengthInBytes > (covers ? 150000 : 200000) || _art.length >= 9) {
        return false;
      }
      final image = MemoryImage(
        raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes),
      );
      _art[url] = (
        image: image,
        expires: record['validUntil'] as int,
        quickLink: quickLinks.contains(url),
      );
      _decodeArtwork(url, image);
      return true;
    } catch (_) {
      return false;
    }
  }

  // The crop is normalized. Reuse this same cache key in WordmarkImage
  // rather than decoding an entire 2048px export for a compact header.
  static ImageProvider wordmarkImage(MemoryImage image) =>
      ResizeImage(image, width: 640, allowUpscaling: false);

  // Use the same key for warm-up and compact, square Woo thumbnails. A
  // larger placement keeps the source image, including after rotation.
  static bool isSquareCover(String url) => url.endsWith('-768x768.jpg');

  // Preserve the original bytes in _art
  // so a larger view, rotation or reuse outside a quick link can use them.
  static ImageProvider displayImage(
    String url,
    MemoryImage image, {
    required double screenPixels,
    double? targetPixels,
    bool prefetch = false,
  }) {
    if (isSquareCover(url) &&
        ((prefetch && screenPixels > 0 && screenPixels <= 800) ||
            (targetPixels != null && targetPixels > 0 && targetPixels <= 448))) {
      return ResizeImage(image, width: 448, allowUpscaling: false);
    }
    if (!url.endsWith('.webp') ||
        !screenPixels.isFinite ||
        screenPixels <= 0 ||
        screenPixels >= 1080) {
      return image;
    }
    final small = _art[url]?.quickLink == true;
    if (small && !prefetch && targetPixels == null) return image;
    // Reserve a third of the screen rounded up to a 64-pixel cache bucket.
    final width = small
        ? (screenPixels / 3 / 64).ceil() * 64
        : screenPixels.round();
    if (targetPixels != null && targetPixels > width) return image;
    return ResizeImage(image, width: width, allowUpscaling: false);
  }

  // Decode only the first-screen bundle (seven static images and two covers)
  // while the catalog and router are starting. AppNetworkImage resolves these
  // very same MemoryImages. URL matching and HTTP expiry still apply there.
  static void _decodeArtwork(String url, MemoryImage image) {
    final provider = url.contains('#wm=')
        ? wordmarkImage(image)
        : displayImage(
            url,
            image,
            screenPixels:
                PaintingBinding
                    .instance
                    .platformDispatcher
                    .implicitView
                    ?.physicalSize
                    .width ??
                0,
            prefetch: true,
          );
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        info.dispose();
      },
      onError: (Object error, StackTrace? stack) {
        stream.removeListener(listener);
        forget(url);
      },
    );
    stream.addListener(listener);
  }
}
