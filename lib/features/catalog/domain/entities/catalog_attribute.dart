import 'catalog_image.dart';

final _colorWords = RegExp(
  r'(^|[\s_-])(colou?rs?|لون|اللون|ألوان|الوان|الألوان|الالوان)([\s_-]|$)',
  caseSensitive: false,
);
bool isColorAttribute(String key, String label) =>
    _colorWords.hasMatch('$key $label');

class CatalogAttributeTerm {
  const CatalogAttributeTerm({
    required this.id,
    required this.name,
    required this.slug,
    this.image,
  });

  final int id;
  final String name;
  final String slug;

  /// A photo from the public parent gallery, independent of purchasability.
  final CatalogImage? image;
}

class CatalogProductAttribute {
  const CatalogProductAttribute({
    required this.id,
    required this.name,
    required this.taxonomy,
    required this.hasVariations,
    required this.terms,
  });

  final int id;
  final String name;
  final String taxonomy;
  final bool hasVariations;
  final List<CatalogAttributeTerm> terms;
}

class CatalogVariationAttribute {
  const CatalogVariationAttribute({
    required this.name,
    required this.value,
    this.taxonomy = '',
  });

  final String name;
  final String value;
  final String taxonomy;
}
