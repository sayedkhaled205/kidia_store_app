import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/network/launch_cover_service.dart';
import 'package:mobishop_store_app/features/home/data/home_image_prefetch.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';

const _url =
    'https://merchant.example/wp-content/uploads/2026/cover-768x768.jpg';
const _other = 'https://merchant.example/wp-content/uploads/2026/new.webp';

class _NoNetwork extends FileService {
  @override
  Future<FileServiceResponse> get(String url, {Map<String, String>? headers}) =>
      throw StateError('Unexpected fallback');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.woomobile/home_cards');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final bytes = base64Decode(
    'UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA',
  );
  late LaunchCoverService service;
  late List<String> calls;

  setUp(() {
    service = LaunchCoverService(
      origin: 'https://merchant.example',
      fallback: _NoNetwork(),
    );
    calls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'takeCover');
      calls.add(call.arguments as String);
      return {'body': bytes, 'ttlMs': 60000};
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    HomeArtwork.forget(_url);
    HomeArtwork.forget(_other);
  });

  test('only a compact square cover reuses the reduced warm image', () {
    const square =
        'https://merchant.example/wp-content/uploads/cover-768x768.jpg';
    final image = MemoryImage(bytes);
    final warm = HomeArtwork.displayImage(
      square,
      image,
      screenPixels: 720,
      prefetch: true,
    );
    expect((warm as ResizeImage).width, 448);
    expect(
      HomeArtwork.displayImage(
        square,
        image,
        screenPixels: 720,
        targetPixels: 370,
      ),
      warm,
    );
    expect(
      HomeArtwork.displayImage(
        square,
        image,
        screenPixels: 720,
        targetPixels: 500,
      ),
      same(image),
    );
    expect(
      HomeArtwork.displayImage(square, image, screenPixels: 720),
      same(image),
    );
    expect(
      HomeArtwork.displayImage(
        'tall-768x960.jpg',
        image,
        screenPixels: 720,
        targetPixels: 370,
      ),
      same(image),
    );
  });

  test(
    'one response can render before the cache takes the same bytes',
    () async {
      service.register([_url], emptyCache: true);
      HomeArtwork.joinLiveCover(_url, service.warm(_url));
      expect(await HomeArtwork.pending(_url), isTrue);
      expect(HomeArtwork.pending(_url), isNull);
      final cover = HomeArtwork.lookup(_url)!;
      expect(cover.bytes, bytes);
      expect(HomeArtwork.lookup(_other), isNull);
      final disk = await service.get(_url);
      expect(await disk.content.single, same(cover.bytes));
      expect(calls, [_url]);
      expect(HomeArtwork.lookup(_url, now: disk.validTill), isNull);
      expect(
        HomeArtwork.lookup(_url, now: disk.validTill, placeholder: true),
        isNull,
      );
    },
  );

  test('a warm cache and unadvertised URLs stay on the usual path', () {
    service.register([_url]);
    HomeArtwork.joinLiveCover(_url, service.warm(_url));
    expect(HomeArtwork.pending(_url), isNull);
    service.register([_url], emptyCache: true);
    expect(service.warm(_other), isNull);
    expect(calls, isEmpty);
  });

  test('a replacement launch invalidates a pending display response', () async {
    service.register([_url], emptyCache: true);
    HomeArtwork.joinLiveCover(_url, service.warm(_url));
    service.register([_other], emptyCache: true);
    expect(await HomeArtwork.pending(_url), isFalse);
    expect(HomeArtwork.lookup(_url), isNull);
  });

  test(
    'a missing response, wrong URL or expired bytes release the slot',
    () async {
      for (final data in <LaunchCoverBytes?>[
        null,
        (
          url: _other,
          bytes: bytes,
          validTill: DateTime.now().add(const Duration(minutes: 1)),
        ),
        (url: _url, bytes: bytes, validTill: DateTime.now()),
      ]) {
        HomeArtwork.joinLiveCover(_url, Future.value(data));
        expect(await HomeArtwork.pending(_url), isFalse);
        expect(HomeArtwork.pending(_url), isNull);
        expect(HomeArtwork.lookup(_url), isNull);
      }
    },
  );

  testWidgets('a mounted card resolves the exact URL before disk completion', (
    tester,
  ) async {
    final live = Completer<LaunchCoverBytes?>();
    HomeArtwork.joinLiveCover(_url, live.future);
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: AppNetworkImage(
            imageUrl: _url,
            width: 120,
            height: 120,
            decodeAtDisplaySize: true,
          ),
        ),
      ),
    );
    expect(HomeArtwork.lookup(_url), isNull);
    live.complete((
      url: _url,
      bytes: bytes,
      validTill: DateTime.now().add(const Duration(minutes: 1)),
    ));
    await tester.pump();
    await tester.pump();
    final key = HomeArtwork.displayImage(
      _url,
      HomeArtwork.lookup(_url)!,
      screenPixels: tester.view.physicalSize.width,
      targetPixels: 120 * tester.view.devicePixelRatio,
    );
    expect(find.image(key), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
