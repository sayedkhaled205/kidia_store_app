import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../features/home/data/home_image_prefetch.dart' show HomeArtwork;
import 'wordmark_image.dart';
import 'display_sized_cached_image.dart';

class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    required this.imageUrl,
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.borderRadius,
    this.backgroundColor,
    this.semanticLabel,
    this.placeholder,
    this.errorWidget,
    this.trimTransparentPadding = false,
    this.contentAspectRatio = 0,
    this.decodeAtDisplaySize = false,
    this.retryOnTap = true,
  });

  final String imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Alignment alignment;
  final BorderRadius? borderRadius;
  final Color? backgroundColor;
  final String? semanticLabel;
  final Widget? placeholder;
  final Widget? errorWidget;
  final bool trimTransparentPadding;
  final double contentAspectRatio;
  final bool decodeAtDisplaySize;

  /// Disable when the containing card owns the tap (for example, navigation).
  /// Foreground recovery is independent of this setting.
  final bool retryOnTap;

  @override
  Widget build(BuildContext context) => _ImageRecovery(
    imageUrl: imageUrl,
    retryOnTap: retryOnTap,
    builder: (context, retryKey, onError) =>
        _buildImage(context, retryKey, onError),
  );

  Widget _buildImage(
    BuildContext context,
    Key retryKey,
    Widget Function(Widget) onError,
  ) {
    final Widget image = Semantics(
      image: true,
      label: semanticLabel,
      // A live product/category without imagery remains a real record. Show
      // its finite placeholder immediately, without requesting an empty URL.
      child: imageUrl.trim().isEmpty
          ? errorWidget ??
                AppNetworkImageError(
                  width: width,
                  height: height,
                  backgroundColor: backgroundColor,
                )
          : trimTransparentPadding &&
                kIsWeb &&
                wordmarkAspectRatio(imageUrl) > 0
          ? WebWordmarkImage(
              url: imageUrl,
              width: width ?? 160,
              height: height ?? 56,
              fallback: errorWidget ?? const SizedBox.shrink(),
            )
          : trimTransparentPadding && !kIsWeb
          ? WordmarkImage(
              contentAspectRatio: contentAspectRatio,
              url: imageUrl,
              width: width ?? 160,
              height: height ?? 56,
              fallback: errorWidget ?? const SizedBox.shrink(),
            )
          : kIsWeb
          ? Image.network(
              imageUrl,
              key: retryKey,
              width: width,
              height: height,
              fit: fit,
              alignment: alignment,
              // Public merchant images may not allow cross-origin byte reads.
              // Load the HTML image directly instead of waiting for a failed
              // CORS fetch before displaying the same image in the preview.
              webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
              loadingBuilder: (context, child, progress) => progress == null
                  ? child
                  : (placeholder ??
                        AppNetworkImageLoading(
                          width: width,
                          height: height,
                          backgroundColor: backgroundColor,
                        )),
              errorBuilder: (context, error, stackTrace) => onError(
                errorWidget ??
                    AppNetworkImageError(
                      width: width,
                      height: height,
                      backgroundColor: backgroundColor,
                    ),
              ),
            )
          : _nativeImage(context, retryKey, onError),
    );

    if (borderRadius == null) {
      return image;
    }

    return ClipRRect(borderRadius: borderRadius!, child: image);
  }

  ImageProvider _packagedImage(BuildContext context, MemoryImage image) {
    if (!decodeAtDisplaySize) return image;
    final density = MediaQuery.devicePixelRatioOf(context);
    return HomeArtwork.displayImage(
      imageUrl,
      image,
      screenPixels: MediaQuery.sizeOf(context).width * density,
      targetPixels: width == null ? null : width! * density,
    );
  }

  Widget _nativeImage(
    BuildContext context,
    Key retryKey,
    Widget Function(Widget) onError,
  ) {
    final packaged = HomeArtwork.lookup(imageUrl);
    if (packaged != null) {
      if (decodeAtDisplaySize && HomeArtwork.isSquareCover(imageUrl)) {
        return LayoutBuilder(
          builder: (ctx, bounds) {
            final density = MediaQuery.devicePixelRatioOf(ctx);
            final pixels = Size(width ?? bounds.maxWidth, height ?? bounds.maxHeight)
                .longestSide * density;
            return Image(
              image: HomeArtwork.displayImage(
                imageUrl,
                packaged,
                screenPixels: MediaQuery.sizeOf(ctx).width * density,
                targetPixels: pixels,
              ),
              width: width,
              height: height,
              fit: fit,
              alignment: alignment,
              errorBuilder: (ctx, error, stack) {
                HomeArtwork.forget(imageUrl);
                return _cachedImage(retryKey, onError);
              },
            );
          },
        );
      }
      return Image(
        image: _packagedImage(context, packaged),
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        errorBuilder: (context, error, stack) {
          HomeArtwork.forget(imageUrl);
          return _cachedImage(retryKey, onError);
        },
      );
    }
    final reading = HomeArtwork.pending(imageUrl);
    if (reading != null) {
      return FutureBuilder<bool>(
        future: reading,
        builder: (ctx, state) {
          if (state.connectionState == ConnectionState.done) {
            return _nativeImage(ctx, retryKey, onError);
          }
          // A native cover fetch may already be refreshing this exact URL.
          // Keep its bundled placeholder visible without starting another GET.
          if (HomeArtwork.lookup(imageUrl, placeholder: true) != null) {
            return _loadingImage(ctx);
          }
          return SizedBox(width: width, height: height);
        },
      );
    }
    if (!decodeAtDisplaySize) return _cachedImage(retryKey, onError);
    return LayoutBuilder(
      builder: (context, constraints) {
        final renderWidth =
            width ??
            (constraints.hasBoundedWidth ? constraints.maxWidth : null);
        final cacheWidth =
            renderWidth != null && renderWidth.isFinite && renderWidth > 0
            ? (renderWidth * MediaQuery.devicePixelRatioOf(context)).ceil()
            : null;
        if (cacheWidth == null ||
            (fit != BoxFit.cover && fit != BoxFit.contain)) {
          return _cachedImage(retryKey, onError);
        }
        final renderHeight =
            height ??
            (constraints.hasBoundedHeight ? constraints.maxHeight : null);
        return Image(
          key: retryKey,
          // The decoder already scales this thumbnail to the physical crop.
          // Sample it bilinearly without creating a second mipmap chain.
          filterQuality: FilterQuality.low,
          image: DisplaySizedCachedImage(
            imageUrl,
            targetWidth: cacheWidth,
            targetHeight:
                renderHeight != null &&
                    renderHeight.isFinite &&
                    renderHeight > 0
                ? (renderHeight * MediaQuery.devicePixelRatioOf(context)).ceil()
                : null,
            fit: fit,
          ),
          width: width,
          height: height,
          fit: fit,
          alignment: alignment,
          frameBuilder: (context, child, frame, synchronous) =>
              frame != null ? child : _loadingImage(context),
          errorBuilder: (context, error, stack) => onError(
            errorWidget ??
                AppNetworkImageError(
                  width: width,
                  height: height,
                  backgroundColor: backgroundColor,
                ),
          ),
        );
      },
    );
  }

  Widget _loadingImage(BuildContext context) {
    final loading =
        placeholder ??
        AppNetworkImageLoading(
          width: width,
          height: height,
          backgroundColor: backgroundColor,
        );
    // Once expired, artwork can only bridge loading. A newer cached file,
    // a fresh response or an error always replaces it.
    final pending = HomeArtwork.lookup(imageUrl, placeholder: true);
    if (pending == null) return loading;
    return Image(
      image: _packagedImage(context, pending),
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      errorBuilder: (context, error, stack) => loading,
    );
  }

  Widget _cachedImage(Key retryKey, Widget Function(Widget) onError) =>
      CachedNetworkImage(
        key: retryKey,
        imageUrl: imageUrl,
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        fadeInDuration: const Duration(milliseconds: 65),
        fadeOutDuration: const Duration(milliseconds: 40),
        placeholderFadeInDuration: const Duration(milliseconds: 120),
        placeholder: (BuildContext context, String url) => _loadingImage(context),
        errorWidget: (BuildContext context, String url, Object error) {
          return onError(
            errorWidget ??
                AppNetworkImageError(
                  width: width,
                  height: height,
                  backgroundColor: backgroundColor,
                ),
          );
        },
      );
}

class _ImageRecovery extends StatefulWidget {
  const _ImageRecovery({
    required this.imageUrl,
    required this.builder,
    required this.retryOnTap,
  });
  final String imageUrl;
  final bool retryOnTap;
  final Widget Function(BuildContext, Key, Widget Function(Widget)) builder;
  @override
  State<_ImageRecovery> createState() => _ImageRecoveryState();
}

class _ImageRecoveryState extends State<_ImageRecovery>
    with WidgetsBindingObserver {
  int _attempt = 0;
  bool _failed = false;
  bool _wasPaused = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant _ImageRecovery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _failed = false;
      _attempt++;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _wasPaused = true;
    if (state == AppLifecycleState.resumed && _wasPaused) {
      _wasPaused = false;
      if (TickerMode.valuesOf(context).enabled &&
          (ModalRoute.of(context)?.isCurrent ?? true)) {
        _retry();
      }
    }
  }

  void _retry() {
    if (!mounted || !_failed || widget.imageUrl.trim().isEmpty) return;
    setState(() {
      _failed = false;
      _attempt++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final attempt = _attempt;
    return widget.builder(context, ValueKey((widget.imageUrl, attempt)), (
      fallback,
    ) {
      if (attempt == _attempt) _failed = true;
      if (!widget.retryOnTap) return fallback;
      final label = Localizations.localeOf(context).languageCode == 'ar'
          ? 'إعادة تحميل الصورة'
          : 'Retry image';
      return Semantics(
        button: true,
        label: label,
        child: Tooltip(
          message: label,
          child: GestureDetector(
            onTap: _retry,
            behavior: HitTestBehavior.opaque,
            child: fallback,
          ),
        ),
      );
    });
  }
}

class AppNetworkImageLoading extends StatefulWidget {
  const AppNetworkImageLoading({
    super.key,
    this.width,
    this.height,
    this.backgroundColor,
  });

  final double? width;
  final double? height;
  final Color? backgroundColor;

  @override
  State<AppNetworkImageLoading> createState() {
    return _AppNetworkImageLoadingState();
  }
}

class _AppNetworkImageLoadingState extends State<AppNetworkImageLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);

    _animation = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    final Color baseColor =
        widget.backgroundColor ?? colorScheme.surfaceContainerHighest;

    final Color highlightColor = colorScheme.surfaceContainerLow;

    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: AnimatedBuilder(
        animation: _animation,
        builder: (BuildContext context, Widget? child) {
          return ColoredBox(
            color: Color.lerp(baseColor, highlightColor, _animation.value)!,
            child: child,
          );
        },
        child: Center(
          child: Icon(
            Icons.image_outlined,
            size: 28,
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
          ),
        ),
      ),
    );
  }
}

class AppNetworkImageError extends StatelessWidget {
  const AppNetworkImageError({
    super.key,
    this.width,
    this.height,
    this.backgroundColor,
    this.iconSize = 30,
  });

  final double? width;
  final double? height;
  final Color? backgroundColor;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return SizedBox(
      width: width,
      height: height,
      child: ColoredBox(
        color: backgroundColor ?? colorScheme.surfaceContainerHighest,
        child: Center(
          child: Icon(
            Icons.broken_image_outlined,
            size: iconSize,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
