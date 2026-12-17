import 'package:flutter/material.dart';
import 'package:mobishop_store_app/features/catalog/presentation/catalog_copy.dart';
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';
import 'catalog_toolbar_panel.dart';

abstract final class CatalogSizeSheet {
  static Future<CatalogSizeSelection?> show(
    BuildContext context, {
    required List<CatalogSizeOption> options,
    required CatalogProductFilters selectedFilters,
    bool belowToolbar = false,
    bool colors = false,
    CatalogProductListController? sizeOptionsSource,
  }) {
    final initialSelection = colors
        ? selectedFilters.colors
        : selectedFilters.sizes;
    Widget optionsPanel(List<CatalogSizeOption> values) => _CatalogOptionPanel(
      options: values,
      activeColors: colors ? const [] : selectedFilters.colors,
      loadAllColors: sizeOptionsSource?.sizesAcrossColors,
      initialSelection: initialSelection,
      colors: colors,
      showTitle: !belowToolbar,
    );
    Widget panel(BuildContext context) => sizeOptionsSource == null
        ? optionsPanel(options)
        : ListenableBuilder(
            listenable: sizeOptionsSource,
            builder: (context, child) =>
                optionsPanel(sizeOptionsSource.state.availableSizes),
          );
    if (belowToolbar) {
      return showCatalogToolbarPanel<CatalogSizeSelection>(
        context,
        builder: panel,
      );
    }
    return showModalBottomSheet<CatalogSizeSelection>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: panel,
    );
  }
}

class CatalogSizeSelection {
  const CatalogSizeSelection({
    this.options = const [],
    this.clearColors = false,
  });
  final bool clearColors;
  final List<CatalogSizeOption> options;
}

class _CatalogOptionPanel extends StatefulWidget {
  const _CatalogOptionPanel({
    required this.options,
    required this.initialSelection,
    required this.activeColors,
    required this.loadAllColors,
    required this.colors,
    required this.showTitle,
  });
  final List<CatalogSizeOption> options;
  final List<CatalogSizeOption> initialSelection;
  final List<CatalogSizeOption> activeColors;
  final Future<List<CatalogSizeOption>?> Function()? loadAllColors;
  final bool colors;
  final bool showTitle;
  @override
  State<_CatalogOptionPanel> createState() => _CatalogOptionPanelState();
}

class _CatalogOptionPanelState extends State<_CatalogOptionPanel> {
  List<CatalogSizeOption>? _allColors;
  bool _loading = false;
  bool _failed = false;

  Future<void> _showAllColors() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final sizes = await widget.loadAllColors!();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = sizes == null;
      _allColors = sizes;
    });
  }

  late final Map<String, CatalogSizeOption> _selected = {
    for (final option in widget.initialSelection) option.key: option,
  };
  @override
  Widget build(BuildContext context) {
    final copy = CatalogCopy.of(context);
    final theme = Theme.of(context);
    final available = _allColors ?? widget.options;
    final offered = {
      for (final option in widget.initialSelection) option.key,
      for (final option in available) option.key,
    };
    final options = <String, CatalogSizeOption>{
      for (final option in widget.initialSelection) option.key: option,
      for (final option in _selected.values) option.key: option,
      for (final option in available) option.key: option,
    }.values;
    final prefix = widget.colors ? 'catalog-color' : 'catalog-size';
    Widget chipGroup({required List<Widget> children}) {
      final chips = Wrap(spacing: 8, runSpacing: 2, children: children);
      if (widget.colors) return chips;
      // Selection is already shown by the fill and stroke. Keep keyboard
      // focus, hover and accessibility feedback without a fading press pulse.
      return Theme(
        data: theme.copyWith(
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
        ),
        child: chips,
      );
    }

    final buttonStyle = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(42)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 12),
      ),
      textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 14)),
    );
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .55,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.showTitle) ...[
                Text(
                  widget.colors ? copy.chooseColor : copy.chooseSize,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (widget.activeColors.isNotEmpty &&
                  widget.loadAllColors != null)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _allColors != null
                            ? copy.allColors
                            : widget.activeColors
                                  .map((color) => color.label)
                                  .join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_allColors == null)
                      TextButton(
                        key: const Key('catalog-size-all-colors'),
                        onPressed: _loading ? null : _showAllColors,
                        child: Text(_failed ? copy.retry : copy.allColors),
                      ),
                  ],
                ),
              if (_loading) const LinearProgressIndicator(),
              Flexible(
                child: SingleChildScrollView(
                  child: options.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            widget.colors ? copy.noColors : copy.noSizes,
                          ),
                        )
                      : chipGroup(
                          children: [
                            for (final option in options)
                              // Selecting one chip should not repaint all of its siblings.
                              RepaintBoundary(
                                key: ValueKey(option.key),
                                child: StatefulBuilder(
                                  builder: (context, refreshChip) => FilterChip(
                                    chipAnimationStyle: ChipAnimationStyle(
                                      selectAnimation:
                                          AnimationStyle.noAnimation,
                                      avatarDrawerAnimation:
                                          AnimationStyle.noAnimation,
                                    ),
                                    key: Key(
                                      '$prefix-${option.taxonomy}-${option.term}',
                                    ),
                                    label: Text(option.label),
                                    labelStyle: theme.textTheme.labelLarge
                                        ?.copyWith(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                          color:
                                              _selected.containsKey(option.key)
                                              ? theme.colorScheme.primary
                                              : theme.colorScheme.onSurface,
                                        ),
                                    avatar:
                                        widget.colors &&
                                            _color(option.label) != null
                                        ? Container(
                                            width: 12,
                                            height: 12,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: _color(option.label),
                                              border: Border.all(
                                                color: theme
                                                    .colorScheme
                                                    .outlineVariant,
                                              ),
                                            ),
                                          )
                                        : null,
                                    selected: _selected.containsKey(option.key),
                                    showCheckmark: false,
                                    visualDensity: const VisualDensity(
                                      horizontal: -2,
                                      vertical: -1,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    labelPadding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    shape: const _SelectionBorder(),
                                    backgroundColor: theme.colorScheme.surface,
                                    selectedColor: theme.colorScheme.primary
                                        .withValues(alpha: .08),
                                    side: BorderSide(
                                      color: _selected.containsKey(option.key)
                                          ? theme.colorScheme.primary
                                          : theme.colorScheme.outlineVariant,
                                      width: _selected.containsKey(option.key)
                                          ? 1.5
                                          : 1,
                                    ),
                                    onSelected: (value) => refreshChip(() {
                                      if (value) {
                                        _selected[option.key] = option;
                                      } else {
                                        _selected.remove(option.key);
                                        // A live refresh can retire a selected option.
                                        // Drop its chip when it is no longer selected.
                                        if (!offered.contains(option.key)) {
                                          setState(() {});
                                        }
                                      }
                                    }),
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: Key('$prefix-reset'),
                      style: buttonStyle,
                      onPressed: () => setState(_selected.clear),
                      child: Text(copy.reset),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      key: Key('$prefix-apply'),
                      style: buttonStyle,
                      onPressed: _loading
                          ? null
                          : () => Navigator.of(context).pop(
                              CatalogSizeSelection(
                                clearColors: _allColors != null,
                                options: List.unmodifiable(_selected.values),
                              ),
                            ),
                      child: Text(copy.apply),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color? _color(String label) => switch (label.trim().toLowerCase()) {
    'red' ||
    'ط·آ£ط·آ­ط¸â€¦ط·آ±' ||
    'ط·آ§ط·آ­ط¸â€¦ط·آ±' => const Color(0xFFE47782),
    'orange' || 'ط·آ¨ط·آ±ط·ع¾ط¸â€ڑط·آ§ط¸â€‍ط¸ظ¹' => const Color(0xFFEBA24E),
    'pink' ||
    'ط¸ث†ط·آ±ط·آ¯ط¸ظ¹' ||
    'ط·آ¨ط¸ظ¹ط¸â€ ط¸ئ’' => const Color(0xFFDA88B8),
    'brown' || 'ط·آ¨ط¸â€ ط¸ظ¹' => const Color(0xFFAA7662),
    'yellow' ||
    'ط·آ£ط·آµط¸ظ¾ط·آ±' ||
    'ط·آ§ط·آµط¸ظ¾ط·آ±' => const Color(0xFFE5CC63),
    'blue' ||
    'ط·آ£ط·آ²ط·آ±ط¸â€ڑ' ||
    'ط·آ§ط·آ²ط·آ±ط¸â€ڑ' => const Color(0xFF83ADD6),
    'green' ||
    'ط·آ£ط·آ®ط·آ¶ط·آ±' ||
    'ط·آ§ط·آ®ط·آ¶ط·آ±' => const Color(0xFF85B995),
    'white' || 'ط·آ£ط·آ¨ط¸ظ¹ط·آ¶' || 'ط·آ§ط·آ¨ط¸ظ¹ط·آ¶' => Colors.white,
    'black' || 'ط·آ£ط·آ³ط¸ث†ط·آ¯' || 'ط·آ§ط·آ³ط¸ث†ط·آ¯' => Colors.black,
    'grey' || 'gray' || 'ط·آ±ط¸â€¦ط·آ§ط·آ¯ط¸ظ¹' => Colors.grey,
    _ => null,
  };
}

// Material normally interpolates the chip stroke even when FilterChip's
// selection animation is off. Snap just this stroke. Keep the same chip,
// focus, semantics and geometry during the state change.
class _SelectionBorder extends RoundedRectangleBorder {
  const _SelectionBorder({
    super.side,
    super.borderRadius = const BorderRadius.all(Radius.circular(12)),
  });

  // Keep the idle inset when the selected stroke thickens by half a
  // pixel. A tap must not reflow the Wrap or move its neighbours.
  @override
  EdgeInsetsGeometry get dimensions => const EdgeInsets.all(1);

  @override
  _SelectionBorder copyWith({
    BorderSide? side,
    BorderRadiusGeometry? borderRadius,
  }) => _SelectionBorder(
    side: side ?? this.side,
    borderRadius: borderRadius ?? this.borderRadius,
  );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is _SelectionBorder && a.borderRadius == borderRadius) return this;
    return super.lerpFrom(a, t);
  }
}
