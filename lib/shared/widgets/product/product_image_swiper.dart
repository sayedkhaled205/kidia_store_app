import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:mobishop_store_app/shared/widgets/common/image_page_scroll_physics.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_image.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';
import 'catalog_photo_viewport.dart';

class ProductImageSwiper extends StatefulWidget {
  const ProductImageSwiper({
    required this.imageUrls,
    required this.semanticLabel,
    this.compactCoverUrl,
    super.key,
    this.enabled = false,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.showIndicator = true,
  });

  final List<String> imageUrls;
  final String semanticLabel;
  final String? compactCoverUrl;
  final bool enabled;
  final BoxFit fit;
  final Alignment alignment;
  final bool showIndicator;

  @override
  State<ProductImageSwiper> createState() => _ProductImageSwiperState();
}

class _ProductImageSwiperState extends State<ProductImageSwiper> {
  int _page = 0;

  List<String> get _images => widget.imageUrls
      .map((String url) => url.trim())
      .where((String url) => url.isNotEmpty)
      .toSet()
      .toList(growable: false);

  @override
  void didUpdateWidget(covariant ProductImageSwiper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_page >= _images.length) {
      _page = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<String> images = _images;
    if (images.isEmpty) {
      return const AppNetworkImageError();
    }
    final swipe = widget.enabled && images.length > 1;
    // A grid can have multiple cards loading while the user scrolls.
    // Keep their placeholders still. Each thumbnail otherwise ticks a separate
    // pulsing animation until its own response arrives.
    const loading = TickerMode(enabled: false, child: AppNetworkImageLoading());
    Widget image(int index) {
      final label = swipe
          ? '${widget.semanticLabel} ${index + 1}'
          : widget.semanticLabel;
      final standard = AppNetworkImage(
        imageUrl: images[index],
        decodeAtDisplaySize: true,
        placeholder: loading,
        fit: widget.fit,
        alignment: widget.alignment,
        semanticLabel: label,
      );
      // Only the cover has an alternate resolution. Swiping still uses the
      // original gallery URLs, ordering and page count.
      if (index != 0) return standard;
      final compact = widget.compactCoverUrl;
      if (compact == null || compact.isEmpty || compact == images.first) {
        return standard;
      }
      // Wait for the real card bounds before selecting a single request.
      // Don't add the alternate resolution as another gallery photo.
      return LayoutBuilder(
        builder: (context, constraints) {
          final pixels =
              constraints.biggest.longestSide *
              MediaQuery.devicePixelRatioOf(context);
          if (pixels > CatalogImage.compactPixels) return standard;
          return AppNetworkImage(
            imageUrl: compact,
            decodeAtDisplaySize: true,
            placeholder: loading,
            fit: widget.fit,
            alignment: widget.alignment,
            semanticLabel: label,
            errorWidget: standard,
            retryOnTap: false,
          );
        },
      );
    }

    Widget cover() => CatalogPhotoViewport.cover(context, image(0), loading);
    if (!swipe) return cover();
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        PageView.builder(
          physics: const ImagePageScrollPhysics(),
          scrollBehavior: const MaterialScrollBehavior().copyWith(
            dragDevices: {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.stylus,
              PointerDeviceKind.invertedStylus,
              PointerDeviceKind.trackpad,
            },
          ),
          key: ValueKey<String>(
            'product-image-swiper-${images.join('|').hashCode}',
          ),
          itemCount: images.length,
          onPageChanged: (int page) => setState(() => _page = page),
          itemBuilder: (BuildContext context, int index) =>
              index == 0 ? cover() : image(index),
        ),
        if (widget.showIndicator)
          PositionedDirectional(
            start: 8,
            end: 8,
            bottom: 7,
            // Isolate the six small blurred shadows from the scrolling grid.
            child: RepaintBoundary(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List<Widget>.generate(
                  images.length.clamp(0, 6).toInt(),
                  (int index) => AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: index == _page ? 13 : 5,
                    height: 5,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: index == _page
                          ? Colors.white
                          : Colors.white.withValues(alpha: .56),
                      borderRadius: BorderRadius.circular(99),
                      boxShadow: const <BoxShadow>[
                        BoxShadow(color: Colors.black26, blurRadius: 2),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
