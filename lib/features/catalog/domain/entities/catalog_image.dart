class CatalogImage {
  const CatalogImage({
    required this.source,
    this.thumbnail,
    this.cardVariant,
    this.compactVariant,
    this.name = '',
    this.alt = '',
  });

  final Uri source;
  final Uri? thumbnail;
  final Uri? cardVariant;
  // An advertised intermediate image for small cards. The detail source and
  // the full-width card variant stay independent of the layout.
  final Uri? compactVariant;
  static const compactPixels = 768;
  // Only use an explicitly supplied high-resolution variant for cards.
  // Product details keep the original; small thumbnails are never promoted.
  Uri get cardSource => cardVariant ?? source;

  // Some catalogs omit the thumbnail or repeat the full gallery URL.
  // Reuse an advertised compact image for the small tiles in either case.
  Uri get thumbnailSource => thumbnail != null && thumbnail != source
      ? thumbnail!
      : compactVariant ?? source;
  final String name;
  final String alt;
}
