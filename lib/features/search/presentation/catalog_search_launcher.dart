import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobishop_store_app/core/config/app_config.dart';
import 'package:mobishop_store_app/features/catalog/presentation/catalog_copy.dart';
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_product_list_provider.dart';
import 'package:mobishop_store_app/features/page_builder/presentation/providers/cms_page_layout_providers.dart';
import 'package:mobishop_store_app/features/search/presentation/product_search_field.dart';

typedef _SearchChoice = ({String query, int? productId});

Future<void> showCatalogSearch(
  BuildContext context, {
  String initialQuery = '',
}) async {
  final choice = await showGeneralDialog<_SearchChoice>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black54,
    transitionDuration: Duration.zero,
    pageBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
        ) => _CatalogSearchOverlay(initialQuery: initialQuery),
  );
  if (!context.mounted || choice == null) return;
  if (choice.productId != null) {
    context.push('/product/${choice.productId}');
    return;
  }

  final normalizedQuery = choice.query;
  context.push('/search?q=${Uri.encodeQueryComponent(normalizedQuery)}');
  _startSubmittedSearch(context, normalizedQuery);
}

// Start the route's own read on confirmation, before the next build and its
// auxiliary requests. No listener on text editing and no search analytics here.
void _startSubmittedSearch(BuildContext context, String query) {
  if (kIsWeb || AppConfig.isCmsPreview) return;
  final ProviderContainer container;
  try {
    container = ProviderScope.containerOf(context, listen: false);
  } on StateError {
    return;
  }
  final state = container.read(cmsPageLayoutProvider('catalog'));
  final layout = state.value;
  // Never guess a page size when the layout is loading or being replaced.
  if (layout == null || state.isLoading || state.hasError) return;
  final size = layout
      .element('product_grid')
      .number(
        'products_per_page',
        const CatalogProductListRequest().pageSize.toDouble(),
      );
  if (!size.isFinite) return;
  final request = CatalogProductListRequest(
    title: CatalogCopy.of(context).search,
    search: query,
    searchOnly: true,
    pageSize: size.round(),
  );
  final subscription = container.listen(
    catalogProductListControllerProvider(request),
    (_, _) {},
    fireImmediately: true,
  );
  // Bridge only the handoff to CatalogProductListView. The route then owns
  // the subscription, including retries, updates and normal auto-disposal.
  WidgetsBinding.instance.addPostFrameCallback((_) => subscription.close());
}

class _CatalogSearchOverlay extends StatefulWidget {
  const _CatalogSearchOverlay({required this.initialQuery});

  final String initialQuery;

  @override
  State<_CatalogSearchOverlay> createState() => _CatalogSearchOverlayState();
}

class _CatalogSearchOverlayState extends State<_CatalogSearchOverlay> {
  late final TextEditingController _controller;
  bool _measuredEdit = false;

  // QA only. Report the edit-to-frame interval without the query or key.
  void _measureFirstEdit(String value) {
    if (_measuredEdit || value.isEmpty) return;
    _measuredEdit = true;
    final timer = Stopwatch()..start();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        debugPrint(
          'SearchTiming edit_to_frame_us ${timer.elapsedMicroseconds}',
        );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    final query = widget.initialQuery.trim();
    _controller = TextEditingController.fromValue(
      TextEditingValue(
        text: query,
        selection: TextSelection.collapsed(offset: query.length),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final String query = _controller.text.trim();
    if (query.isEmpty) {
      return;
    }
    Navigator.of(context).pop<_SearchChoice>((query: query, productId: null));
  }

  @override
  Widget build(BuildContext context) {
    final CatalogCopy copy = CatalogCopy.of(context);
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: AlignmentDirectional.topCenter,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 0),
            child: Material(
              key: const Key('catalog-search-top-overlay'),
              color: colors.surface,
              elevation: 2,
              shadowColor: Colors.black26,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.hardEdge,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: SizedBox(
                  key: const Key('catalog-search-field-frame'),
                  height: 48,
                  child: RepaintBoundary(
                    child: ProductSearchField(
                      fieldKey: const Key('catalog-search-overlay-field'),
                      controller: _controller,
                      autofocus: true,
                      onChanged: AppConfig.isTestBuild
                          ? _measureFirstEdit
                          : null,
                      onProduct: (id) => Navigator.of(
                        context,
                      ).pop<_SearchChoice>((query: '', productId: id)),
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        // This field takes focus as soon as the overlay opens.
                        // Paint its final outline before autofocus runs.
                        enabledBorder: InputDecorationTheme.of(
                          context,
                        ).focusedBorder,
                        isDense: true,
                        contentPadding: const EdgeInsetsDirectional.only(
                          start: 12,
                          end: 4,
                        ),
                        hintText: copy.searchHint,
                        hintFadeDuration: Duration.zero,
                        prefixIcon: const Icon(Icons.search_rounded, size: 24),
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 42,
                          minHeight: 40,
                        ),
                        suffixIconConstraints: const BoxConstraints.tightFor(
                          width: 44,
                          height: 44,
                        ),
                        suffixIcon: IconButton(
                          key: const Key('catalog-search-overlay-submit'),
                          tooltip: copy.search,
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          onPressed: _submit,
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
