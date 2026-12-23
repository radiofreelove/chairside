import 'package:flutter/rendering.dart';

/// Where [box] is on the screen, or would be if it were scrolled into sight.
Rect placeOf(RenderBox box, [Rect? part]) => MatrixUtils.transformRect(
  box.getTransformTo(null),
  part ?? Offset.zero & box.size,
);
