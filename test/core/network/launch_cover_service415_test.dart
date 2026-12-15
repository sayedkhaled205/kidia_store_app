import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/network/launch_cover_service.dart';

class _Offline extends FileService {
  final misses = <String>[];
  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    misses.add(url);
    throw StateError('normal disk cache fallback');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.woomobile/home_cards');
  const a = 'https://fashion.example/wp-content/uploads/2026/a-768x768.jpg';
  const b = 'https://fashion.example/wp-content/uploads/2026/b-768x768.jpg';
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late _Offline normal;
  late LaunchCoverService service;
  late List<String> calls;
  var response = <String, dynamic>{};
  setUp(() {
    calls = [];
    normal = _Offline();
    service = LaunchCoverService(
      origin: 'https://fashion.example',
      fallback: normal,
    );
    response = {
      'body': Uint8List.fromList([255, 216, 255, 217]),
      'ttlMs': 1000,
    };
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'takeCover') throw StateError('wrong method');
      calls.add(call.arguments as String);
      return response;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('a clean cache overlaps setup and joins the same request', () async {
    service.register([a, b], emptyCache: true);
    service.warm(a);
    service.warm(a);
    service.warm('https://fashion.example/wp-content/uploads/unlisted.jpg');
    await Future<void>.delayed(Duration.zero);
    expect(calls, [a]);
    expect((await service.get(a)).contentLength, 4);
    expect(calls, [a]);
    expect(normal.misses, isEmpty);
  });

  test('an existing cache always reads disk before starting a GET', () async {
    service.register([a]);
    service.warm(a);
    await Future<void>.delayed(Duration.zero);
    expect(calls, isEmpty);
    await service.get(a);
    expect(calls, [a]);
  });

  test('early failure cannot cause a second native GET', () async {
    response = {};
    service.register([a], emptyCache: true);
    service.warm(a);
    await expectLater(service.get(a), throwsStateError);
    expect(calls, [a]);
    expect(normal.misses, [a]);
  });

  test('each advertised photo joins once and retains expiry', () async {
    service.register([a, b]);
    final before = DateTime.now();
    final data = await Future.wait([service.get(a), service.get(b)]);
    expect(calls, [a, b]);
    for (final file in data) {
      expect(file.fileExtension, '.jpg');
      expect(file.statusCode, 200);
      expect(file.contentLength, 4);
      expect(await file.content.single, response['body']);
      expect(file.validTill.isAfter(before), true);
      expect(
        file.validTill.isAfter(DateTime.now().add(const Duration(seconds: 1))),
        false,
      );
    }
    await expectLater(service.get(a), throwsStateError);
    expect(normal.misses, [a]);
    expect(calls, [a, b]);
  });

  test('never join external, modified or conditional requests', () async {
    for (final bad in [
      a.replaceFirst('fashion.example', 'example.org'),
      a.replaceFirst('fashion.example', 'fashion.example.evil.example'),
      a.replaceFirst('fashion.example', 'fashion.example:8443'),
      a.replaceFirst('2026', '2026/%2e%2e'),
      a.replaceFirst('2026', '2026%2fx'),
      a.replaceFirst('2026', 'a/../2026'),
      '$a?token=x',
      '$a#crop',
      'https://fashion.example/wp-content/uploads/../../a.jpg',
    ]) {
      service.register([bad]);
      await expectLater(service.get(bad), throwsStateError);
    }
    service.register([a]);
    await expectLater(service.get(b), throwsStateError);
    await expectLater(
      service.get(a, headers: {'If-None-Match': 'etag'}),
      throwsStateError,
    );
    expect(calls, isEmpty);
  });

  test('missing channel or invalid bytes and lifetimes fall back', () async {
    for (final invalid in <Map<String, dynamic>>[
      {},
      {...response, 'body': Uint8List(0)},
      {...response, 'body': Uint8List(196609)},
      {...response, 'ttlMs': 0},
      {...response, 'ttlMs': 3600001},
    ]) {
      response = invalid;
      service.register([a]);
      await expectLater(service.get(a), throwsStateError);
    }
    messenger.setMockMethodCallHandler(channel, null);
    service.register([a]);
    await expectLater(service.get(a), throwsStateError);
    expect(normal.misses.length, 6);
  });
}
