import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../commerce/commerce_connection.dart';
import '../config/app_config.dart';

/// Android's public Home optimization supports root WooCommerce stores only.
/// Check the original text, before a URI parser can collapse path segments.
String? nativeHomeOrigin(String store) {
  final match = RegExp(
    r'^https://([a-zA-Z0-9.-]+)(?::443)?/?$',
  ).firstMatch(store.trim());
  if (match == null) return null;
  final host = match[1]!.toLowerCase();
  final parts = host.split('.');
  if (host.length > 253 ||
      parts.length < 2 ||
      !RegExp(r'^[a-z]').hasMatch(parts.last) ||
      parts.last == 'local' ||
      parts.last == 'localhost' ||
      parts.any(
        (label) =>
            !RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$').hasMatch(label),
      )) {
    return null;
  }
  return 'https://$host';
}

typedef LaunchCoverBytes = ({String url, Uint8List bytes, DateTime validTill});

/// Reuse Android's HTTPS connection for the two leading card photos when
/// they changed since packaging. The normal shared cache owns all disk reads,
/// coalescing and writes. No second request on a memory, disk or bundle hit.
class LaunchCoverService extends FileService {
  LaunchCoverService({required String origin, FileService? fallback})
    : _origin = nativeHomeOrigin(origin),
      _fallbackOverride = fallback;

  final String? _origin;
  static String? get activeOrigin => _service?._origin;

  static const _channel = MethodChannel('app.woomobile/home_cards');
  static LaunchCoverService? _service;
  final FileService? _fallbackOverride;
  late final FileService _fallback = _fallbackOverride ?? HttpFileService();
  final _pending = <String>{};
  final _age = Stopwatch();

  static void install(String store) {
    final origin = nativeHomeOrigin(store);
    if (kIsWeb ||
        AppConfig.isCmsPreview ||
        origin == null ||
        AppConfig.commercePlatform != CommercePlatform.wooCommerce ||
        defaultTargetPlatform != TargetPlatform.android ||
        _service != null) {
      return;
    }
    final service = _service = LaunchCoverService(origin: origin);
    CachedNetworkImageProvider.defaultCacheManager = DeferredImageCache(
      () => CacheManager(Config(DefaultCacheManager.key, fileService: service)),
    );
  }

  // The disk cache is still the sole writer. On a clean install only, the
  // same live, unbundled requests may overlap its first SQLite open.
  final _early = <String, Future<_CoverResponse?>>{};
  int _generation = 0;
  bool _emptyCache = false;

  static void onLaunch(Object? urls, {bool emptyCache = false}) =>
      _service?.register(urls, emptyCache: emptyCache);

  static Future<LaunchCoverBytes?>? warmIfCleanInstall(String url) =>
      _service?.warm(url);

  // The card can decode the exact live response while the normal cache
  // persists it. Observing this future never consumes the cache's GET.
  Future<LaunchCoverBytes?>? warm(String url) {
    if (!_emptyCache ||
        !_pending.contains(url) ||
        _age.elapsedMilliseconds >= 5000) {
      return null;
    }
    final generation = _generation;
    final request = _early.putIfAbsent(url, () => _takeCover(url));
    return request.then<LaunchCoverBytes?>((file) {
      if (file == null ||
          generation != _generation ||
          _age.elapsedMilliseconds >= 5000 ||
          !file.validTill.isAfter(DateTime.now())) {
        return null;
      }
      return (url: url, bytes: file._bytes, validTill: file.validTill);
    });
  }

  void register(Object? urls, {bool emptyCache = false}) {
    _generation++;
    _emptyCache = emptyCache;
    _early.clear();
    _pending.clear();
    if (_origin == null || urls is! List || urls.length > 2) return;
    for (final url in urls.whereType<String>()) {
      if (url.length > 2048 ||
          !url.startsWith('$_origin/wp-content/uploads/') ||
          RegExp(r'%(?![89A-Fa-f][0-9A-Fa-f])').hasMatch(url) ||
          url.contains('\\') ||
          url.split('/').any((segment) => segment == '..' || segment == '.')) {
        continue;
      }
      final uri = Uri.tryParse(url);
      if (uri == null ||
          uri.hasQuery ||
          uri.hasFragment ||
          !uri.path.startsWith('/wp-content/uploads/') ||
          !RegExp(
            r'\.(jpe?g|png|webp)$',
            caseSensitive: false,
          ).hasMatch(uri.path)) {
        continue;
      }
      _pending.add(url);
    }
    _age
      ..reset()
      ..start();
  }

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final early = _early.remove(url);
    if (_pending.remove(url) &&
        _age.elapsedMilliseconds < 5000 &&
        (headers == null || headers.isEmpty)) {
      final file = await (early ?? _takeCover(url));
      if (file != null && file.validTill.isAfter(DateTime.now())) return file;
    }
    return _fallback.get(url, headers: headers);
  }

  Future<_CoverResponse?> _takeCover(String url) async {
    try {
      final data = await _channel
          .invokeMapMethod<String, dynamic>('takeCover', url)
          .timeout(const Duration(milliseconds: 1700), onTimeout: () => null);
      final bytes = data?['body'];
      final ttl = data?['ttlMs'];
      if (bytes is Uint8List &&
          bytes.isNotEmpty &&
          bytes.length <= 196608 &&
          ttl is int &&
          ttl > 0 &&
          ttl <= 3600000) {
        if (AppConfig.isTestBuild) {
          debugPrint('HomeTiming android_cover_joined');
        }
        return _CoverResponse(
          bytes,
          DateTime.now().add(Duration(milliseconds: ttl)),
          url.substring(url.lastIndexOf('.')).toLowerCase(),
        );
      }
    } catch (_) {
      // Missing native channel, invalid response or timeout. Fall through.
    }
    return null;
  }
}

// CacheManager eagerly opens the database and creates the cache directory.
// Install the same manager for all readers before runApp, but wait for a real
// request before doing either operation. Fresh, matching bundled assets need
// neither. The standard ImageCacheManager still owns resizing and coalescing.
@visibleForTesting
class DeferredImageCache extends BaseCacheManager with ImageCacheManager {
  DeferredImageCache(this._create);

  final CacheManager Function() _create;
  CacheManager? _opened;
  CacheManager get _cache => _opened ??= _create();

  // Inherit the package's File return type without importing its file backend.
  @override
  getSingleFile(String url, {String? key, Map<String, String>? headers}) =>
      _cache.getSingleFile(url, key: key, headers: headers);

  @override
  @Deprecated('Use getFileStream')
  Stream<FileInfo> getFile(
    String url, {
    String? key,
    Map<String, String>? headers,
  }) => _cache.getFile(url, key: key, headers: headers);

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => _cache.getFileStream(
    url,
    key: key,
    headers: headers,
    withProgress: withProgress,
  );

  @override
  Future<FileInfo> downloadFile(
    String url, {
    String? key,
    Map<String, String>? authHeaders,
    bool force = false,
  }) => _cache.downloadFile(
    url,
    key: key,
    authHeaders: authHeaders,
    force: force,
  );

  @override
  Future<FileInfo?> getFileFromCache(
    String key, {
    bool ignoreMemCache = false,
  }) => _cache.getFileFromCache(key, ignoreMemCache: ignoreMemCache);

  @override
  Future<FileInfo?> getFileFromMemory(String key) =>
      _cache.getFileFromMemory(key);

  @override
  putFile(
    String url,
    Uint8List fileBytes, {
    String? key,
    String? eTag,
    Duration maxAge = const Duration(days: 30),
    String fileExtension = 'file',
  }) => _cache.putFile(
    url,
    fileBytes,
    key: key,
    eTag: eTag,
    maxAge: maxAge,
    fileExtension: fileExtension,
  );

  @override
  putFileStream(
    String url,
    Stream<List<int>> source, {
    String? key,
    String? eTag,
    Duration maxAge = const Duration(days: 30),
    String fileExtension = 'file',
  }) => _cache.putFileStream(
    url,
    source,
    key: key,
    eTag: eTag,
    maxAge: maxAge,
    fileExtension: fileExtension,
  );

  @override
  Future<void> removeFile(String key) => _cache.removeFile(key);

  @override
  Future<void> emptyCache() => _cache.emptyCache();

  @override
  Future<void> dispose() async {
    await _opened?.dispose();
  }
}

class _CoverResponse implements FileServiceResponse {
  _CoverResponse(this._bytes, this.validTill, this.fileExtension);
  final Uint8List _bytes;
  @override
  final DateTime validTill;
  @override
  final String fileExtension;
  @override
  int get statusCode => 200;
  @override
  String? get eTag => null;
  @override
  int get contentLength => _bytes.length;
  @override
  Stream<List<int>> get content => Stream.value(_bytes);
}
