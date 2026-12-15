import 'package:mobishop_store_app/features/catalog/data/models/catalog_json.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';

class CatalogImageModel extends CatalogImage {
  const CatalogImageModel({
    required super.source,
    super.thumbnail,
    super.cardVariant,
    super.compactVariant,
    super.name,
    super.alt,
  });

  static CatalogImageModel? tryParse(dynamic value) {
    final Map<String, dynamic>? json = CatalogJson.object(value);
    if (json == null) {
      return null;
    }

    final Uri? source = CatalogJson.webUri(json['src'] ?? json['source']);
    if (source == null) {
      return null;
    }

    final variants = _cardVariants(json['srcset']);
    return CatalogImageModel(
      source: source,
      thumbnail: CatalogJson.webUri(json['thumbnail']),
      cardVariant: variants.large,
      compactVariant: variants.compact,
      name: CatalogJson.string(json['name']),
      alt: CatalogJson.string(json['alt']),
    );
  }

  static final _candidate = RegExp(r'^\s*(\S+)\s+(\d+)w\s*$');

  static ({Uri? large, Uri? compact}) _cardVariants(dynamic srcset) {
    if (srcset is! String) return (large: null, compact: null);
    Uri? large, compact;
    int? largeWidth;
    var compactWidth = 1440;
    // 1440 physical pixels cover even a full-width 480px phone card at DPR3.
    for (final candidate in srcset.split(',')) {
      final match = _candidate.firstMatch(candidate);
      if (match == null) continue;
      final width = int.tryParse(match[2]!);
      if (width == null || width < CatalogImage.compactPixels) continue;
      // A larger candidate cannot improve a previously validated URL.
      if (width >= 1440
          ? largeWidth != null && width >= largeWidth
          : width >= compactWidth) {
        continue;
      }
      final uri = CatalogJson.webUri(match[1]);
      if (uri == null) continue;
      if (width >= 1440) {
        large = uri;
        largeWidth = width;
      } else if (uri.scheme == 'https') {
        compact = uri;
        compactWidth = width;
      }
    }
    return (large: large, compact: compact);
  }
}
