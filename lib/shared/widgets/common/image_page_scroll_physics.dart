import 'package:flutter/widgets.dart';

/// A quicker snap for image pagers, retaining Flutter's drag and fling targets.
class ImagePageScrollPhysics extends PageScrollPhysics {
  const ImagePageScrollPhysics({super.parent});

  @override
  ImagePageScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      ImagePageScrollPhysics(parent: buildParent(ancestor));

  // Critical damping (c = 2 * sqrt(m * k)) avoids bounce at the next image.
  @override
  SpringDescription get spring =>
      const SpringDescription(mass: 1, stiffness: 4900, damping: 140);
}