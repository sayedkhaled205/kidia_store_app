import 'dart:convert';

// Browser storage keeps its existing JSON format; native gzip uses dart:io.
Future<String> encodeCatalogSnapshot(String raw) async => raw;

Future<String> decodeCatalogSnapshot(String raw, int maxCharacters) async =>
    raw;

Future<String> writeCatalogEntries(List<String> parts) async => parts.join();

Future<Map<String, String>> readCatalogEntries(
  String raw,
  int maxCharacters,
) async => parseCatalogEntries(raw, maxCharacters);

/// Re-encode entries only on initial load. Never splice untrusted raw text
/// from preferences into a new snapshot.
Map<String, String> parseCatalogEntries(String raw, int maxCharacters) {
  if (raw.length > maxCharacters) {
    throw const FormatException('Catalog snapshot exceeds its size limit');
  }
  final entries = <String, String>{};
  final decoded = jsonDecode(raw) as Map<String, dynamic>;
  for (final entry in decoded.entries.take(96)) {
    final value = entry.value;
    if (value is Map &&
        value['saved'] is int &&
        value['headers'] is Map &&
        value.containsKey('data')) {
      entries[entry.key] = jsonEncode(value);
    }
  }
  return entries;
}
