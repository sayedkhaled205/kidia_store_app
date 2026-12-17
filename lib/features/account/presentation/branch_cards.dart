import 'package:flutter/material.dart';

import '../domain/privacy_page_block.dart';

/// Recognizes the directory's repeated heading, address, phone and directions.
/// Keep the ordinary article reader for unfamiliar or incomplete directories.
/// The caller checks contact destinations before handing them to the OS.
Widget? buildBranchCards(
  BuildContext context,
  List<PrivacyBlock> blocks,
  Future<void> Function(Uri) onContact,
) {
  final rows = blocks.where((b) => b.content.isNotEmpty).toList();
  final children = <Widget>[];
  final theme = Theme.of(context).textTheme;
  var foundBranch = false;
  for (var i = 0; i < rows.length; i++) {
    final row = rows[i];
    if (row.spans.any((s) => s.linkUri != null)) return null;

    // Some merchants put the translated name just before each heading.
    final bilingual =
        row.type == PrivacyBlockType.paragraph &&
        i + 1 < rows.length &&
        rows[i + 1].isBranchHeading &&
        row.direction != rows[i + 1].direction;
    if (!row.isBranchHeading && !bilingual) {
      final title = row.type == PrivacyBlockType.heading1;
      if (!title && row.type != PrivacyBlockType.paragraph) return null;
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            row.content,
            textDirection: row.direction,
            style: title ? theme.titleLarge : theme.bodyMedium,
          ),
        ),
      );
      continue;
    }

    final name = bilingual ? rows[++i] : row;
    if (i + 3 >= rows.length) return null;
    final address = rows[++i];
    final phone = rows[++i];
    final map = rows[++i].action;
    final number = phone.spans.where((s) => s.linkUri != null).singleOrNull;
    final tel = number?.linkUri;
    if (name.spans.any((s) => s.linkUri != null) ||
        address.type != PrivacyBlockType.paragraph ||
        address.spans.any((s) => s.linkUri != null) ||
        phone.type != PrivacyBlockType.paragraph ||
        number == null ||
        !RegExp(r'[0-9]').hasMatch(number.text) ||
        tel == null ||
        tel.scheme != 'tel' ||
        map == null ||
        map.scheme != 'https' ||
        !const {'www.google.com', 'maps.app.goo.gl'}.contains(map.host)) {
      return null;
    }
    // A second call link repeats the same number after the map.
    if (i + 1 < rows.length && rows[i + 1].action == tel) i++;
    foundBranch = true;
    children.add(
      _BranchCard(
        name: name,
        alternate: bilingual ? row : null,
        address: address,
        number: number.text.trim(),
        onMap: () => onContact(map),
        onCall: () => onContact(tel),
      ),
    );
  }
  if (!foundBranch) return null;
  return SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );
}

extension on PrivacyBlock {
  String get content => spans.map((s) => s.text).join().trim();

  bool get isBranchHeading =>
      type == PrivacyBlockType.heading2 || type == PrivacyBlockType.heading3;

  Uri? get action => type == PrivacyBlockType.paragraph
      ? spans.where((s) => s.text.trim().isNotEmpty).singleOrNull?.linkUri
      : null;

  // A street number can precede the first letter of an Arabic address.
  TextDirection get direction {
    final first = RegExp(r'[A-Za-z\u0590-\u08ff]').firstMatch(content);
    return first != null && first[0]!.codeUnitAt(0) >= 0x0590
        ? TextDirection.rtl
        : TextDirection.ltr;
  }
}

class _BranchCard extends StatelessWidget {
  const _BranchCard({
    required this.name,
    required this.alternate,
    required this.address,
    required this.number,
    required this.onMap,
    required this.onCall,
  });

  final PrivacyBlock name;
  final PrivacyBlock? alternate;
  final PrivacyBlock address;
  final String number;
  final VoidCallback onMap;
  final VoidCallback onCall;

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final text = theme.textTheme;
    final preferAlternate = alternate?.direction == Directionality.of(context);
    final title = preferAlternate ? alternate! : name;
    final subtitle = preferAlternate ? name : alternate;
    final mapLabel = ar ? 'الخريطة' : 'Directions';
    final callLabel = ar ? 'اتصال' : 'Call';
    const padding = EdgeInsets.symmetric(horizontal: 10, vertical: 8);
    const size = Size(0, 44);
    final map = FilledButton.icon(
      style: FilledButton.styleFrom(minimumSize: size, padding: padding),
      onPressed: onMap,
      icon: const Icon(Icons.directions_outlined, size: 20),
      label: Text(mapLabel, semanticsLabel: '$mapLabel ${title.content}'),
    );
    final call = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(minimumSize: size, padding: padding),
      onPressed: onCall,
      icon: const Icon(Icons.call_outlined, size: 18),
      label: Text(callLabel, semanticsLabel: '$callLabel ${title.content}'),
    );
    return Card.outlined(
      color: colors.surface,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title.content,
                    textDirection: title.direction,
                    style: text.titleLarge,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle.content,
                    textDirection: subtitle.direction,
                    style: text.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            SelectableText(
              address.content,
              textDirection: address.direction,
              style: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: SelectableText(
                number,
                textDirection: TextDirection.ltr,
                style: text.titleMedium,
                onTap: onCall,
              ),
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(14);
                if (constraints.maxWidth < 110 + 12 * scale) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [map, const SizedBox(height: 6), call],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: map),
                    const SizedBox(width: 10),
                    Expanded(child: call),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
