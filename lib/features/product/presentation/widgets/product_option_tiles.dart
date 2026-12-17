import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mobishop_store_app/features/product/application/product_detail_controller.dart';
import 'package:mobishop_store_app/features/product/presentation/widgets/unavailable_product_option.dart';
import 'package:mobishop_store_app/shared/widgets/common/app_network_image.dart';

/// Product colors and sizes share a square footprint above the color caption.
class ProductOptionTiles extends StatelessWidget {
  const ProductOptionTiles({
    required this.controller,
    required this.group,
    this.height = 52,
    this.radius = 8,
    super.key,
  });

  final ProductDetailController controller;
  final ProductOptionGroup group;
  final double height, radius;

  // Older page layouts default to chips. Keep the same square footprint
  // for photo variants and their sizes, including the quick-add sheet.
  static bool shouldUse(
    ProductDetailController controller,
    ProductOptionGroup group,
    String? style,
  ) {
    if (style == 'tiles') return true;
    if (style == 'dropdown') return false;
    if (group.isSize) {
      return controller.product?.hasSizeGuideService == true ||
          controller.product?.sizeChart != null ||
          controller.variations.any((variation) => variation.image != null);
    }
    return group.isColor &&
        group.values.any(
          (option) =>
              controller.imageForOption(group.key, option.value) != null,
        );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final selected = controller.selectedAttributes[group.key];
    final colorGroup = group.isColor;
    final square = colorGroup || group.isSize;
    final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
      1.0,
      1.8,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = colorGroup ? 10.0 : 8.0;
        final minimum = 48 * scale;
        final columns = ((constraints.maxWidth + gap) / (minimum + gap))
            .floor()
            .clamp(1, 6);
        // Compact chip settings can be smaller than the original square tiles.
        final side = height < 44 ? 52.0 : height;
        final width = square
            ? math.min(constraints.maxWidth, side * scale)
            : math.min(
                96 * scale,
                (constraints.maxWidth - gap * (columns - 1)) / columns,
              );
        final tileHeight = square ? width : math.max(height, 44.0) * scale;
        // Leave room for captions without enlarging photos or size tiles.
        final slotWidth = colorGroup
            ? math.min(constraints.maxWidth, width + 4 * scale)
            : width;
        final corner = square ? radius.clamp(6.0, 12.0) : radius;
        final border = BorderRadius.circular(corner);
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final option in group.values)
              Builder(
                builder: (context) {
                  final available = controller.isOptionAvailable(
                    group.key,
                    option.value,
                  );
                  final active = selected == option.value && available;
                  final image = colorGroup
                      ? controller.imageForOption(group.key, option.value)
                      : null;
                  final label = Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          option.label,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: colorGroup ? 12 : 14,
                            fontWeight: active && !colorGroup
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: available
                                ? colors.onSurface
                                : colors.onSurface.withValues(alpha: .35),
                          ),
                        ),
                      ),
                    ),
                  );
                  final content = image == null
                      ? label
                      : Opacity(
                          opacity: available ? 1 : .55,
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: AppNetworkImage(
                              decodeAtDisplaySize: true,
                              imageUrl: image.thumbnailSource.toString(),
                              fit: BoxFit.cover,
                              borderRadius: BorderRadius.circular(corner - 2),
                              errorWidget: const Icon(
                                Icons.broken_image_outlined,
                              ),
                              placeholder: const SizedBox.expand(),
                            ),
                          ),
                        );
                  final tile = SizedBox(
                    key: Key('product-option-${group.key}-${option.value}'),
                    width: width,
                    height: tileHeight,
                    child: Material(
                      // Apply the selected outline on the same frame as stock.
                      animationDuration: Duration.zero,
                      color: colors.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: border,
                        side: BorderSide(
                          color: active
                              ? colorGroup &&
                                        colors.brightness == Brightness.light
                                    ? Colors.black
                                    : colors.onSurface
                              : colors.outlineVariant,
                          width: active ? 1.5 : .8,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: available
                          ? content
                          : UnavailableProductOption(
                              borderRadius: border,
                              desaturate: image != null,
                              child: content,
                            ),
                    ),
                  );
                  return Semantics(
                    button: true,
                    selected: active,
                    enabled: available,
                    label: option.label,
                    child: Tooltip(
                      message: option.label,
                      excludeFromSemantics: true,
                      child: InkWell(
                        borderRadius: border,
                        // The caption shares the hit target, not the ink.
                        splashFactory: colorGroup
                            ? NoSplash.splashFactory
                            : null,
                        highlightColor: colorGroup ? Colors.transparent : null,
                        hoverColor: colorGroup ? Colors.transparent : null,
                        onTap: available
                            ? () => controller.selectOption(
                                group.key,
                                option.value,
                              )
                            : null,
                        child: ExcludeSemantics(
                          child: !colorGroup
                              ? tile
                              : SizedBox(
                                  width: slotWidth,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      tile,
                                      if (image != null) ...[
                                        const SizedBox(height: 4),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            option.label,
                                            key: Key(
                                              'product-color-name-${group.key}-${option.value}',
                                            ),
                                            maxLines: 1,
                                            softWrap: false,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w500,
                                              color: available
                                                  ? colors.onSurface
                                                  : colors.onSurface.withValues(
                                                      alpha: .5,
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}
