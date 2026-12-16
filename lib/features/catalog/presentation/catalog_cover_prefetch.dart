import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';

// Preload only the advertised, compact card. Never prefetch a full gallery
// original or send a speculative request to another store or a signed URL.
Uri? compactCoverForCache(CatalogImage? image, Uri origin) {
  final url = image?.compactVariant;
  if (url == null ||
      url == image?.source ||
      origin.scheme != 'https' ||
      origin.host.isEmpty ||
      url.scheme != 'https' ||
      url.host.isEmpty ||
      url.origin != origin.origin ||
      url.userInfo.isNotEmpty ||
      url.hasQuery ||
      url.hasFragment ||
      !url.path.startsWith('/wp-content/uploads/') ||
      !_compactFormat.hasMatch(url.path)) {
    return null;
  }
  return url;
}

final _compactFormat = RegExp(r'\.(jpe?g|webp|png)$', caseSensitive: false);

void prepareCatalogCovers(Iterable<CatalogImage?> images) {
  if (kIsWeb || AppConfig.isCmsPreview) return;
  final origin = Uri.tryParse(AppConfig.apiBaseUrl);
  if (origin == null) return;
  final urls = <Uri>{};
  for (final image in images.take(4)) {
    final url = compactCoverForCache(image, origin);
    if (url == null || !urls.add(url)) continue;
    // Share the disk cache and in-flight transfer with the visible tile.
    Future.sync(
      () => CachedNetworkImageProvider.defaultCacheManager.getSingleFile(
        url.toString(),
      ),
    ).ignore();
  }
}
