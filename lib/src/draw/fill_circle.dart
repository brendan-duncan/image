import 'dart:math';

import '../color/channel.dart';
import '../color/color.dart';
import '../image/image.dart';
import '../util/_circle_test.dart';
import 'blend_mode.dart';
import 'draw_pixel.dart';

/// Fills a circle centered at ([x], [y]) with [color]. [radius] is in pixels.
/// Enable [antialias] to smooth its edge.
///
/// [blend] selects how colors combine. [linearBlend] blends sRGB in linear
/// light. The [maskChannel] of [mask] controls local strength when blending.
/// Modifies and returns [image].
Image fillCircle(Image image,
    {required int x,
    required int y,
    required int radius,
    required Color color,
    bool antialias = false,
    BlendMode blend = BlendMode.alpha,
    bool linearBlend = false,
    Image? mask,
    Channel maskChannel = Channel.luminance}) {
  final radiusSqr = radius * radius;

  final x1 = max(0, x - radius);
  final y1 = max(0, y - radius);
  final x2 = min(image.width - 1, x + radius);
  final y2 = min(image.height - 1, y + radius);
  final range = image.getRange(x1, y1, (x2 - x1) + 1, (y2 - y1) + 1);
  while (range.moveNext()) {
    final p = range.current;
    if (antialias) {
      final a = circleTest(p, x, y, radiusSqr, antialias: antialias);
      if (a > 0) {
        final alpha = color.aNormalized * a;
        drawPixel(image, p.x, p.y, color,
            alpha: alpha,
            blend: blend,
            linearBlend: linearBlend,
            mask: mask,
            maskChannel: maskChannel);
      }
    } else {
      final dx = p.x - x;
      final dy = p.y - y;
      final d2 = dx * dx + dy * dy;
      if (d2 < radiusSqr) {
        drawPixel(image, p.x, p.y, color,
            blend: blend,
            linearBlend: linearBlend,
            mask: mask,
            maskChannel: maskChannel);
      }
    }
  }

  return image;
}
