import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';
import 'package:mobishop_store_app/features/catalog/domain/queries/catalog_product_query.dart';
import 'package:mobishop_store_app/features/catalog/presentation/catalog_copy.dart';
import 'package:mobishop_store_app/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';
import 'package:mobishop_store_app/shared/widgets/product/store_product_card_data.dart';

// A small card-only read never replaces the submitted search, its filters or
// analytics. Disposing the old query also detaches any late response.
final _matches = FutureProvider.autoDispose
    .family<List<CatalogProduct>, String>((ref, term) async {
      final page = await ref
          .watch(catalogRepositoryProvider)
          .getProducts(
            CatalogProductQuery(search: term, perPage: 6, homeCardsOnly: true),
          );
      final ids = <int>{};
      return page.items
          .where((p) => p.id > 0 && p.name.trim().isNotEmpty && ids.add(p.id))
          .take(6)
          .toList(growable: false);
    });

/// Shared by the top search dialog and the editable results-page field.
class ProductSearchField extends StatefulWidget {
  const ProductSearchField({
    super.key,
    this.fieldKey,
    required this.controller,
    required this.decoration,
    required this.onSubmitted,
    required this.onProduct,
    this.autofocus = false,
    this.onChanged,
  });

  final Key? fieldKey;
  final TextEditingController controller;
  final InputDecoration decoration;
  final ValueChanged<String> onSubmitted;
  final ValueChanged<int> onProduct;
  final bool autofocus;
  final ValueChanged<String>? onChanged;

  @override
  State<ProductSearchField> createState() => _ProductSearchFieldState();
}

class _ProductSearchFieldState extends State<ProductSearchField> {
  final _focus = FocusNode();
  final _overlay = OverlayPortalController();
  Timer? _debounce;
  String _term = '';

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focus.dispose();
    super.dispose();
  }

  void _focusChanged() {
    if (!_focus.hasFocus) _dismiss();
  }

  void _dismiss() {
    _debounce?.cancel();
    if (_overlay.isShowing) _overlay.hide();
  }

  void _edit(String text) {
    widget.onChanged?.call(text);
    _dismiss();
    final term = text.trim();
    if (term.characters.length < 2) return;
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted ||
          !_focus.hasFocus ||
          term != widget.controller.text.trim()) {
        return;
      }
      _term = term;
      _overlay.show();
    });
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _overlay,
      overlayChildBuilder: (context, info) {
        // Read the current keyboard on every overlay layout, even when a
        // Scaffold has already consumed the insets for its own content.
        final view = View.of(context);
        final keyboardTop =
            (view.physicalSize.height -
                view.viewInsets.bottom -
                view.padding.bottom) /
            view.devicePixelRatio;
        final field = MatrixUtils.transformRect(
          info.childPaintTransform,
          Offset.zero & info.childSize,
        );
        final top = field.bottom + (widget.autofocus ? 12 : 6);
        final available =
            math.min(info.overlaySize.height, keyboardTop) - top - 8;
        if (field.top < 0 || field.width <= 0 || available < 52) {
          return const SizedBox.shrink();
        }
        // Leave the keyboard clear and start with up to four complete rows.
        // A large system font can still expand each tile within the scroll view.
        final rowHeight = math.max(
          84.0,
          MediaQuery.textScalerOf(context).scale(64) + 20,
        );
        final rows = ((available - 7) / rowHeight).floor().clamp(0, 4);
        return Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: EdgeInsets.only(left: math.max(0, field.left), top: top),
            child: TextFieldTapRegion(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: field.width,
                  maxWidth: field.width,
                  maxHeight: rows == 0 ? available : rows * rowHeight + 7,
                ),
                child: _ProductDropdown(
                  key: ValueKey(_term),
                  term: _term,
                  rowHeight: rowHeight,
                  select: (id) {
                    _dismiss();
                    _focus.unfocus();
                    widget.onProduct(id);
                  },
                ),
              ),
            ),
          ),
        );
      },
      child: TextField(
        key: widget.fieldKey,
        controller: widget.controller,
        focusNode: _focus,
        autofocus: widget.autofocus,
        onChanged: _edit,
        autocorrect: false,
        textAlignVertical: TextAlignVertical.center,
        textInputAction: TextInputAction.search,
        onTapOutside: (_) => _focus.unfocus(),
        onSubmitted: (value) {
          _dismiss();
          widget.onSubmitted(value);
        },
        decoration: widget.decoration,
      ),
    );
  }
}

class _ProductDropdown extends ConsumerStatefulWidget {
  const _ProductDropdown({
    required super.key,
    required this.term,
    required this.rowHeight,
    required this.select,
  });
  final String term;
  final double rowHeight;
  final ValueChanged<int> select;

  @override
  ConsumerState<_ProductDropdown> createState() => _ProductDropdownState();
}

class _ProductDropdownState extends ConsumerState<_ProductDropdown> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final copy = CatalogCopy.of(context);
    final colors = Theme.of(context).colorScheme;
    Widget status(String message) => SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Text(message, textAlign: TextAlign.center),
    );
    return Material(
      key: const Key('product-suggestions'),
      elevation: 6,
      shadowColor: Colors.black38,
      color: colors.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: ref
          .watch(_matches(widget.term))
          .when(
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => status(copy.storeError),
            data: (items) => items.isEmpty
                ? status(copy.noProducts)
                : Scrollbar(
                    controller: _scroll,
                    thumbVisibility: true,
                    thickness: 3,
                    child: ListView.separated(
                      controller: _scroll,
                      primary: false,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        indent: 76,
                        endIndent: 12,
                        color: colors.outlineVariant.withValues(alpha: 0.6),
                      ),
                      itemBuilder: (context, index) => ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: widget.rowHeight - 1,
                        ),
                        child: _ProductOption(
                          product: items[index],
                          select: widget.select,
                        ),
                      ),
                    ),
                  ),
          ),
    );
  }
}

class _ProductOption extends StatelessWidget {
  const _ProductOption({required this.product, required this.select});

  final CatalogProduct product;
  final ValueChanged<int> select;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final price = StoreProductCardData.catalog(
      product,
      shared: true,
    ).currentPrice;
    return InkWell(
      key: ValueKey('suggested-product-${product.id}'),
      onTap: () => select(product.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            ExcludeSemantics(
              child: AppNetworkImage(
                imageUrl:
                    product.primaryImage?.thumbnailSource.toString() ?? '',
                width: 52,
                height: 52,
                borderRadius: BorderRadius.circular(10),
                backgroundColor: colors.surfaceContainerLow,
                decodeAtDisplaySize: true,
                retryOnTap: false,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (price.isNotEmpty)
                    Text(
                      price,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: colors.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
