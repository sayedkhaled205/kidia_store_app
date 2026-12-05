import 'package:flutter/material.dart';
import 'package:mobishop_store_app/features/catalog/presentation/catalog_copy.dart';
import 'package:mobishop_store_app/features/catalog/presentation/controllers/catalog_product_list_controller.dart';
import 'package:mobishop_store_app/features/page_builder/domain/cms_page_layout.dart';

class CatalogPaginationFooter extends StatelessWidget {
  const CatalogPaginationFooter({
    required this.state,
    required this.onRetry,
    required this.onLoadMore,
    required this.onLoadPage,
    required this.settings,
    this.showLoadingStatus = true,
    super.key,
  });

  final CatalogProductListState state;
  final VoidCallback onRetry;
  final VoidCallback onLoadMore;
  final ValueChanged<int> onLoadPage;
  final CmsPageComponent settings;
  final bool showLoadingStatus;

  @override
  Widget build(BuildContext context) {
    final CatalogCopy copy = CatalogCopy.of(context);
    if (state.isLoadingMore && showLoadingStatus) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            Text(copy.loadingMore),
          ],
        ),
      );
    }
    if (state.loadMoreError != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        child: Center(
          child: TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: Text('${copy.loadMoreFailed} · ${copy.retry}'),
          ),
        ),
      );
    }
    final String mode = settings.string('pagination_mode', 'load_more');
    if (!state.hasNextPage && !(mode == 'numbers' && state.hasPreviousPage)) {
      return SizedBox(height: settings.number('pagination_spacing', 16));
    }
    if (mode == 'automatic') return const SizedBox(height: 16);
    final Color background = _cmsColor(
      settings.string('pagination_color', '#1F6F61'),
      Theme.of(context).colorScheme.primary,
    );
    final Color foreground = _cmsColor(
      settings.string('pagination_text_color', '#FFFFFF'),
      Colors.white,
    );
    final double height = settings
        .number('pagination_size', 44)
        .clamp(32, 64)
        .toDouble();
    final double radius = settings
        .number('pagination_radius', 14)
        .clamp(0, 32)
        .toDouble();
    // Shopify's ProductConnection has no exact totals. Render only reachable
    // adjacent pages, never numbered/last-page buttons based on guessedcounts.
    if (state.cursorPagination && mode == 'numbers') {
      final bool rtl = Directionality.of(context) == TextDirection.rtl;
      return Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          settings.number('pagination_spacing', 16),
          16,
          28,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            IconButton(
              tooltip: rtl ? 'الصفحة السابقة' : 'Previous page',
              onPressed: !state.isLoadingMore && state.hasPreviousPage
                  ? () => onLoadPage(state.page - 1)
                  : null,
              icon: const Icon(Icons.navigate_before_rounded),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text('${state.page}'),
            ),
            IconButton(
              tooltip: rtl ? 'الصفحة التالية' : 'Next page',
              onPressed: !state.isLoadingMore && state.hasNextPage
                  ? () => onLoadPage(state.page + 1)
                  : null,
              icon: const Icon(Icons.navigate_next_rounded),
            ),
          ],
        ),
      );
    }
    if (!state.hasNextPage && mode != 'numbers') {
      return const SizedBox(height: 16);
    }
    int pageStart = 1;
    int pageEnd = 0;
    if (mode == 'numbers' && (state.totalPages ?? 0) > 0) {
      final int totalPages = state.totalPages!;
      final int visiblePageCount = totalPages.clamp(1, 7).toInt();
      final int latestStart = (totalPages - visiblePageCount + 1)
          .clamp(1, totalPages)
          .toInt();
      pageStart = (state.page - (visiblePageCount ~/ 2))
          .clamp(1, latestStart)
          .toInt();
      pageEnd = (pageStart + visiblePageCount - 1)
          .clamp(pageStart, totalPages)
          .toInt();
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        settings.number('pagination_spacing', 16),
        16,
        28,
      ),
      child: mode == 'numbers'
          ? Wrap(
              alignment: WrapAlignment.center,
              runSpacing: 6,
              children: <Widget>[
                for (int page = pageStart; page <= pageEnd; page++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: SizedBox.square(
                      dimension: height,
                      child: OutlinedButton(
                        onPressed: state.isLoadingMore || page == state.page
                            ? null
                            : () => onLoadPage(page),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: page == state.page
                              ? background
                              : null,
                          foregroundColor: page == state.page
                              ? foreground
                              : background,
                          disabledForegroundColor: foreground,
                          disabledBackgroundColor: background,
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(radius),
                          ),
                        ),
                        child: Text('$page'),
                      ),
                    ),
                  ),
              ],
            )
          : SizedBox(
              height: height,
              child: FilledButton(
                onPressed: state.isLoadingMore ? null : onLoadMore,
                style: FilledButton.styleFrom(
                  backgroundColor: background,
                  foregroundColor: foreground,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(radius),
                  ),
                ),
                child: Text(settings.string('pagination_label', copy.loadMore)),
              ),
            ),
    );
  }
}

Color _cmsColor(String value, Color fallback) {
  final String hex = value.replaceFirst('#', '');
  final int? parsed = int.tryParse(hex, radix: 16);
  return parsed == null || hex.length != 6
      ? fallback
      : Color(0xFF000000 | parsed);
}
