import 'package:flutter/material.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/widgets/preview_edit_region.dart';
import 'package:mobishop_store_app/core/app_design/app_ui_controls.dart';
import 'package:mobishop_store_app/features/brands/domain/entities/store_brand.dart';
import 'package:mobishop_store_app/features/catalog/presentation/catalog_copy.dart';
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';

class CatalogProductFilterSheet extends StatefulWidget {
  const CatalogProductFilterSheet({
    required this.initialFilters,
    required this.currencyMinorUnit,
    required this.minimumAvailableMinor,
    required this.maximumAvailableMinor,
    required this.brands,
    required this.showPrice,
    required this.showSale,
    required this.showBrand,
    this.showSizes = true,
    this.showColors = true,
    this.showTags = true,
    this.availableSizes = const [],
    this.availableColors = const [],
    this.loadOptions,
    this.brandSource,
    super.key,
  });

  final CatalogProductFilters initialFilters;
  final int currencyMinorUnit;
  final String minimumAvailableMinor;
  final String maximumAvailableMinor;
  final List<StoreBrand> brands;
  final CatalogProductListController? brandSource;
  final bool showPrice;
  final bool showSale;
  final bool showBrand;
  final bool showSizes, showColors;
  final bool showTags;
  final List<CatalogSizeOption> availableSizes, availableColors;
  final Future<CatalogFilterOptions> Function()? loadOptions;

  static Future<CatalogProductFilters?> show(
    BuildContext context, {
    required CatalogProductFilters initialFilters,
    required int currencyMinorUnit,
    required String minimumAvailableMinor,
    required String maximumAvailableMinor,
    required List<StoreBrand> brands,
    Future<List<StoreBrand>>? pendingBrands,
    CatalogProductListController? brandSource,
    bool showPrice = true,
    bool showSale = true,
    bool showBrand = true,
    bool sidePanel = false,
    bool showSizes = true,
    bool showColors = true,
    bool showTags = true,
    List<CatalogSizeOption> availableSizes = const [],
    List<CatalogSizeOption> availableColors = const [],
    Future<CatalogFilterOptions> Function()? loadOptions,
  }) {
    // A filter can open before the first product page. Let the shopper edit
    // immediately and add brands to the same form as soon as they arrive.
    Widget sheet(List<StoreBrand> availableBrands) => CatalogProductFilterSheet(
      initialFilters: initialFilters,
      currencyMinorUnit: currencyMinorUnit,
      minimumAvailableMinor: minimumAvailableMinor,
      maximumAvailableMinor: maximumAvailableMinor,
      brands: availableBrands,
      brandSource: brandSource,
      showPrice: showPrice,
      showSale: showSale,
      showBrand: showBrand,
      showSizes: showSizes,
      showColors: showColors,
      showTags: showTags,
      availableSizes: availableSizes,
      availableColors: availableColors,
      loadOptions: loadOptions,
    );
    Widget withScope(List<StoreBrand> directory) => brandSource == null
        ? sheet(directory)
        : ListenableBuilder(
            listenable: brandSource,
            builder: (_, _) => sheet(directory),
          );
    Widget content() => pendingBrands == null
        ? withScope(brands)
        : FutureBuilder<List<StoreBrand>>(
            future: pendingBrands,
            builder: (_, snapshot) => withScope(snapshot.data ?? brands),
          );
    if (sidePanel) {
      return showGeneralDialog<CatalogProductFilters>(
        context: context,
        useRootNavigator: false,
        transitionDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 100),
        barrierDismissible: true,
        barrierLabel: MaterialLocalizations.of(
          context,
        ).modalBarrierDismissLabel,
        barrierColor: Colors.black45,
        pageBuilder: (context, animation, secondaryAnimation) => Align(
          alignment: Alignment.centerRight,
          child: SizedBox(
            width:
                MediaQuery.sizeOf(context).width *
                AppUiControlsScope.of(
                  context,
                ).numberOr('filters_width_fraction', .75),
            height: double.infinity,
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.horizontal(
                left: Radius.circular(
                  AppUiControlsScope.of(
                    context,
                  ).numberOr('filters_panel_radius', 16),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                child: Column(
                  children: [
                    Align(
                      alignment: Alignment.topRight,
                      child: IconButton(
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).closeButtonTooltip,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                    Expanded(child: content()),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return showModalBottomSheet<CatalogProductFilters>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape:
          AppUiControlsScope.of(
                context,
              ).optionalNumber('filters_panel_radius') ==
              null
          ? null
          : RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(
                  AppUiControlsScope.of(
                    context,
                  ).optionalNumber('filters_panel_radius')!,
                ),
              ),
            ),
      builder: (_) => content(),
    );
  }

  @override
  State<CatalogProductFilterSheet> createState() =>
      _CatalogProductFilterSheetState();
}

class _CatalogProductFilterSheetState extends State<CatalogProductFilterSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _minimumController;
  late final TextEditingController _maximumController;
  late bool _onSaleOnly;
  int? _brandId;
  late String _brandLabel;
  Set<int>? _sizeBrandIds;

  Future<void> _loadSizeBrands() async {
    final source = widget.brandSource;
    if (source == null || !source.state.filters.hasSize) return;
    final state = source.state;
    if (!state.isInitialLoading && state.items.length == state.totalItems) {
      return;
    }
    final ids = await source.brandsForSelectedSizes();
    if (mounted && ids != null) setState(() => _sizeBrandIds = ids);
  }

  String? _rangeError;
  late List<CatalogSizeOption> _sizes, _colors;
  late List<CatalogTagOption> _tags;
  CatalogFilterOptions _options = const CatalogFilterOptions();
  bool _loading = false, _optionsFailed = false;
  Future<void> _loadOptions() async {
    if (widget.loadOptions == null) return;
    setState(() {
      _loading = true;
      _optionsFailed = false;
    });
    try {
      final options = await widget.loadOptions!();
      if (mounted) {
        setState(() {
          _options = options;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _optionsFailed = true;
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _minimumController = TextEditingController(
      text: _minorToDecimal(
        widget.initialFilters.minimumPriceMinor,
        widget.currencyMinorUnit,
      ),
    );
    _maximumController = TextEditingController(
      text: _minorToDecimal(
        widget.initialFilters.maximumPriceMinor,
        widget.currencyMinorUnit,
      ),
    );
    _onSaleOnly = widget.initialFilters.onSaleOnly;
    _brandId = widget.initialFilters.brandId;
    _brandLabel = widget.initialFilters.brandLabel;
    _sizes = [...widget.initialFilters.sizes];
    _colors = [...widget.initialFilters.colors];
    _tags = [...widget.initialFilters.tags];
    _loadSizeBrands();
    _loadOptions();
  }

  @override
  void dispose() {
    _minimumController.dispose();
    _maximumController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final CatalogCopy copy = CatalogCopy.of(context);
    final ThemeData theme = Theme.of(context);
    final ui = AppUiControlsScope.of(context);
    final brands = _brandChoices();
    final selected = _brandId;
    final missingSelection =
        selected != null && !brands.any((brand) => brand.id == selected);
    final String minimumAvailable = _minorToDecimal(
      widget.minimumAvailableMinor,
      widget.currencyMinorUnit,
    );
    final String maximumAvailable = _minorToDecimal(
      widget.maximumAvailableMinor,
      widget.currencyMinorUnit,
    );

    final view = Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        ui.numberOr('filters_side_padding', 20),
        0,
        ui.numberOr('filters_side_padding', 20),
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                copy.filters,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontSize: ui.optionalNumber('filters_title_size'),
                ),
              ),
              const SizedBox(height: 10),
              if (widget.showSale)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(copy.onSaleOnly),
                  secondary: const Icon(Icons.local_offer_outlined),
                  value: _onSaleOnly,
                  onChanged: (bool value) => setState(() {
                    _onSaleOnly = value;
                  }),
                ),
              if (widget.showBrand &&
                  (brands.isNotEmpty || missingSelection)) ...<Widget>[
                const SizedBox(height: 8),
                DropdownButtonFormField<int?>(
                  key: const Key('catalog-brand-filter'),
                  initialValue: selected,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: copy.brand,
                    prefixIcon: const Icon(Icons.verified_outlined),
                  ),
                  items: <DropdownMenuItem<int?>>[
                    DropdownMenuItem<int?>(
                      value: null,
                      child: Text(copy.allBrands),
                    ),
                    // Keep an applied filter removable even after stock changes.
                    if (missingSelection)
                      DropdownMenuItem<int?>(
                        value: selected,
                        enabled: false,
                        child: Text(
                          _brandLabel.isEmpty ? '#$selected' : _brandLabel,
                        ),
                      ),
                    ...brands.map(
                      (StoreBrand brand) => DropdownMenuItem<int?>(
                        value: brand.id,
                        child: Text(
                          brand.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (int? value) => setState(() {
                    _brandId = value;
                    _brandLabel = value == null
                        ? ''
                        : brands.firstWhere((brand) => brand.id == value).name;
                  }),
                ),
              ],
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: LinearProgressIndicator(),
                ),
              if (_optionsFailed)
                TextButton.icon(
                  onPressed: _loadOptions,
                  icon: const Icon(Icons.refresh),
                  label: Text(copy.retry),
                ),
              if (widget.showSizes)
                _choices<CatalogSizeOption>(
                  copy.size,
                  [...widget.availableSizes, ..._options.sizes, ..._sizes],
                  _sizes,
                  (v) => v.label,
                  (v) => setState(() => _sizes = v),
                ),
              if (widget.showColors)
                _choices<CatalogSizeOption>(
                  copy.color,
                  [...widget.availableColors, ..._options.colors, ..._colors],
                  _colors,
                  (v) => v.label,
                  (v) => setState(() => _colors = v),
                ),
              if (widget.showTags)
                _choices<CatalogTagOption>(
                  copy.productTags,
                  [..._options.tags, ..._tags],
                  _tags,
                  (v) => v.label,
                  (v) => setState(() => _tags = v),
                ),
              if (widget.showPrice) const Divider(height: 20),
              if (widget.showPrice) ...[
                TextFormField(
                  key: const Key('catalog-minimum-price'),
                  controller: _minimumController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: copy.minimumPrice,
                    hintText: minimumAvailable.isEmpty
                        ? null
                        : minimumAvailable,
                  ),
                  validator: (value) => _priceValidator(value, copy),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  key: const Key('catalog-maximum-price'),
                  controller: _maximumController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: copy.maximumPrice,
                    hintText: maximumAvailable.isEmpty
                        ? null
                        : maximumAvailable,
                  ),
                  validator: (value) => _priceValidator(value, copy),
                ),
              ],
              if (_rangeError != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  _rangeError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => _submit(copy),
                style: FilledButton.styleFrom(
                  minimumSize:
                      ui.optionalNumber('filters_button_height') == null
                      ? null
                      : Size(64, ui.optionalNumber('filters_button_height')!),
                  shape: ui.optionalNumber('filters_button_radius') == null
                      ? null
                      : RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            ui.optionalNumber('filters_button_radius')!,
                          ),
                        ),
                  textStyle: theme.textTheme.labelLarge?.copyWith(
                    fontSize: ui.optionalNumber('filters_button_font_size'),
                  ),
                ),
                child: Text(copy.apply),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () =>
                    Navigator.of(context).pop(const CatalogProductFilters()),
                child: Text(copy.reset),
              ),
            ],
          ),
        ),
      ),
    );
    return PreviewEditRegion(
      page: 'catalog',
      target: 'controls:filters',
      child: view,
    );
  }

  Widget _choices<T>(
    String title,
    List<T> values,
    List<T> selected,
    String Function(T) label,
    ValueChanged<List<T>> onChange,
  ) {
    final options = values.toSet().toList();
    if (options.isEmpty) return const SizedBox.shrink();
    return _FilterChoiceSection<T>(
      key: ValueKey(title),
      title: title,
      options: options,
      selected: selected,
      label: label,
      onChange: onChange,
    );
  }

  String? _priceValidator(String? value, CatalogCopy copy) {
    final String normalized = _normalizePrice(value ?? '');
    if (normalized.isEmpty) {
      return null;
    }
    if (!RegExp(r'^\d+(?:\.\d+)?$').hasMatch(normalized)) {
      return copy.invalidPrice;
    }
    final int separator = normalized.indexOf('.');
    final int fractionLength = separator < 0
        ? 0
        : normalized.length - separator - 1;
    return fractionLength <= _safeMinorUnit(widget.currencyMinorUnit)
        ? null
        : copy.invalidPrice;
  }

  void _submit(CatalogCopy copy) {
    setState(() {
      _rangeError = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final String minimum = _decimalToMinor(
      _minimumController.text,
      widget.currencyMinorUnit,
    );
    final String maximum = _decimalToMinor(
      _maximumController.text,
      widget.currencyMinorUnit,
    );
    if (minimum.isNotEmpty &&
        maximum.isNotEmpty &&
        BigInt.parse(minimum) > BigInt.parse(maximum)) {
      setState(() {
        _rangeError = copy.invalidRange;
      });
      return;
    }

    Navigator.of(context).pop(
      CatalogProductFilters(
        onSaleOnly: _onSaleOnly,
        minimumPriceMinor: minimum,
        maximumPriceMinor: maximum,
        brandId: _brandId,
        brandLabel: _brandLabel,
        sizes: _sizes,
        colors: _colors,
        tags: _tags,
      ),
    );
  }

  List<StoreBrand> _brandChoices() {
    // Both the preloaded directory and the preview metadata can be store-wide.
    final directory = {
      for (final brand in [...widget.brands, ..._options.brands])
        brand.id: brand,
    };
    final source = widget.brandSource;
    if (source == null) return directory.values.toList();
    final state = source.state;
    final request = source.request;
    if (source.effectiveCategoryId == null &&
        request.brandId == null &&
        request.tagId == null &&
        request.collection.isEmpty &&
        state.search.trim().isEmpty &&
        state.filters.isEmpty) {
      return directory.values.toList();
    }

    final loaded = <int, StoreBrand>{};
    for (final product in state.items) {
      if (!product.isInStock) continue;
      for (final brand in product.brands) {
        final name = catalogFilterLabel(brand.name);
        if (brand.id > 0 && name.isNotEmpty) {
          loaded[brand.id] = StoreBrand(
            id: brand.id,
            name: name,
            slug: brand.slug,
          );
        }
      }
    }
    // Keep the brand list scoped even while counts for later pages load.
    final counts = state.filters.hasSize
        ? _sizeBrandIds
        : state.filterData?.availableBrandIds;
    final choices = <StoreBrand>[];
    for (final id in counts ?? loaded.keys) {
      if (request.brandId != null && request.brandId != id) continue;
      final brand = directory[id] ?? loaded[id];
      if (brand != null) choices.add(brand);
    }
    choices.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return choices;
  }
}

String _minorToDecimal(String source, int minorUnit) {
  final String value = source.trim();
  if (!RegExp(r'^\d+$').hasMatch(value)) {
    return '';
  }
  final int scale = _safeMinorUnit(minorUnit);
  if (scale == 0) {
    return value;
  }
  final String padded = value.padLeft(scale + 1, '0');
  final int split = padded.length - scale;
  final String fraction = padded
      .substring(split)
      .replaceFirst(RegExp(r'0+$'), '');
  return fraction.isEmpty
      ? padded.substring(0, split)
      : '${padded.substring(0, split)}.$fraction';
}

String _decimalToMinor(String source, int minorUnit) {
  final String value = _normalizePrice(source);
  if (value.isEmpty || !RegExp(r'^\d+(?:\.\d+)?$').hasMatch(value)) {
    return '';
  }

  final int scale = _safeMinorUnit(minorUnit);
  final List<String> parts = value.split('.');
  final String whole = parts.first;
  final String fraction = parts.length == 1 ? '' : parts.last;
  final String scaledFraction = scale == 0
      ? ''
      : fraction.padRight(scale, '0').substring(0, scale);
  return BigInt.parse('$whole$scaledFraction').toString();
}

String _normalizePrice(String value) {
  return String.fromCharCodes(
    value.trim().runes.map((rune) {
      if (rune >= 0x0660 && rune <= 0x0669) return rune - 0x0660 + 0x30;
      if (rune >= 0x06f0 && rune <= 0x06f9) return rune - 0x06f0 + 0x30;
      return rune == 0x066b || rune == 0x2c ? 0x2e : rune;
    }),
  );
}

int _safeMinorUnit(int value) {
  if (value < 0) {
    return 0;
  }
  return value > 12 ? 12 : value;
}

class _FilterChoiceSection<T> extends StatefulWidget {
  const _FilterChoiceSection({
    super.key,
    required this.title,
    required this.options,
    required this.selected,
    required this.label,
    required this.onChange,
  });
  final String title;
  final List<T> options, selected;
  final String Function(T) label;
  final ValueChanged<List<T>> onChange;
  @override
  State<_FilterChoiceSection<T>> createState() =>
      _FilterChoiceSectionState<T>();
}

class _FilterChoiceSectionState<T> extends State<_FilterChoiceSection<T>> {
  String search = '';
  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(widget.title),
      subtitle: widget.selected.isEmpty
          ? null
          : Text(
              widget.selected.map(widget.label).join(', '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
      children: [
        if (widget.options.length > 12)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              decoration: InputDecoration(
                hintText: CatalogCopy.of(context).search,
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (value) => setState(() => search = value),
            ),
          ),
        // The tile mounts its children on expansion. Defer the option scan
        // and chip construction until the section is visible.
        Builder(builder: _buildChoices),
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _buildChoices(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ui = AppUiControlsScope.of(context);
    final query = search.toLowerCase();
    final options = widget.options.where(
      (option) => widget.label(option).toLowerCase().contains(query),
    );
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Wrap(
        spacing: ui.numberOr('filters_chip_gap', 6),
        runSpacing: ui.numberOr('filters_chip_gap', 4),
        children: [
          for (final option in options)
            FilterChip(
              chipAnimationStyle: ChipAnimationStyle(
                selectAnimation: AnimationStyle.noAnimation,
                avatarDrawerAnimation: AnimationStyle.noAnimation,
              ),
              label: Text(widget.label(option)),
              selected: widget.selected.contains(option),
              selectedColor: colors.primary.withValues(alpha: .12),
              labelStyle: TextStyle(
                color: colors.onSurface,
                fontSize: ui.optionalNumber('filters_option_size'),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  ui.numberOr('filters_chip_radius', 6),
                ),
              ),
              side: BorderSide(color: colors.primary.withValues(alpha: .3)),
              onSelected: (selected) => widget.onChange(
                selected
                    ? [...widget.selected, option]
                    : widget.selected
                          .where((value) => value != option)
                          .toList(),
              ),
            ),
        ],
      ),
    );
  }
}
