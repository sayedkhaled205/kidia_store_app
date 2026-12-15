import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobishop_store_app/core/network/launch_cover_service.dart';

class _Cache extends Fake implements CacheManager {
  final reads = <String>[];
  int closes = 0;

  @override
  Future<FileInfo?> getFileFromCache(
    String key, {
    bool ignoreMemCache = false,
  }) async {
    reads.add('disk/$key/$ignoreMemCache');
    return null;
  }

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) {
    reads.add('image/$url/$key/$withProgress/${headers?['Accept']}');
    return const Stream.empty();
  }

  @override
  Future<void> dispose() async {
    closes++;
  }
}

void main() {
  test('an unused manager never opens the cache', () async {
    final cache = DeferredImageCache(() => throw StateError('opened'));
    await cache.dispose();
  });

  test(
    'concurrent readers share the same store and preserve options',
    () async {
      final store = _Cache();
      var opens = 0;
      final cache = DeferredImageCache(() {
        opens++;
        return store;
      });
      expect(opens, 0);
      final disk = cache.getFileFromCache('key', ignoreMemCache: true);
      final second = cache.getFileFromCache('key2');
      expect(opens, 1);
      expect(await disk, isNull);
      expect(await second, isNull);
      await cache
          .getImageFile(
            'url',
            key: 'custom',
            headers: const {'Accept': 'image/jpeg'},
            withProgress: true,
          )
          .drain<void>();
      expect(opens, 1);
      expect(store.reads, [
        'disk/key/true',
        'disk/key2/false',
        'image/url/custom/true/image/jpeg',
      ]);
      await cache.dispose();
      expect(store.closes, 1);
    },
  );
}
