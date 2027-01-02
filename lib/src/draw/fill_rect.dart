import 'dart:math';

import '../color/channel.dart';
import '../color/color.dart';
import '../image/image.dart';
import '../util/_circle_test.dart';
import '../util/_fill_color.dart';
import '../util/math_util.dart';

/// Fills the rectangle from ([x1], [y1]) to ([x2], [y2]) with [color]. Use
/// [radius] for rounded corners. For square corners disabling [alphaBlend]
/// replaces pixels directly, bypassing the mask.
///
/// The [maskChannel] of [mask] controls local strength when blending. Modifies
/// and returns [src].
Image fillRect(Image src,
    {required int x1,
    required int y1,
    required int x2,
    required int y2,
    required Color color,
    num radius = 0,
    bool alphaBlend = true,
    Image? mask,
    Channel maskChannel = Channel.luminance}) {
  // The alpha of a 3 channel color is 0 in most formats, but it is opaque.
  final alpha = color.length == 3 ? 1 : color.aNormalized;
  if (alphaBlend && alpha == 0) {
    return src;
  }

  color = fillColor(src, color);

  final left = min(x1, x2);
  final top = min(y1, y2);
  final right = max(x1, x2);
  final bottom = max(y1, y2);
  if (right < 0 || bottom < 0 || left >= src.width || top >= src.height) {
    return src;
  }

  // The part of the rectangle that is inside the image.
  final xx0 = max(left, 0);
  final yy0 = max(top, 0);
  final xx1 = min(right, src.width - 1);
  final yy1 = min(bottom, src.height - 1);
  final ww = (xx1 - xx0) + 1;
  final hh = (yy1 - yy0) + 1;

  // Fill a rounded rect
  if (radius > 0) {
    final rad = radius.round();
    final rad2 = rad * rad;
    // The corners belong to the whole rectangle, even if it is partly visible.
    final c1x = left + rad;
    final c1y = top + rad;
    final c2x = right - rad + 1;
    final c2y = top + rad;
    final c3x = right - rad + 1;
    final c3y = bottom - rad + 1;
    final c4x = left + rad;
    final c4y = bottom - rad + 1;

    final iter = src.getRange(xx0, yy0, ww, hh);
    while (iter.moveNext()) {
      final p = iter.current;
      final px = p.x;
      final py = p.y;

      num a = 1;
      if (px < c1x && py < c1y) {
        a = circleTest(p, c1x, c1y, rad2);
        if (a == 0) {
          continue;
        }
      } else if (px > c2x && py < c2y) {
        a = circleTest(p, c2x, c2y, rad2);
        if (a == 0) {
          continue;
        }
      } else if (px > c3x && py > c3y) {
        a = circleTest(p, c3x, c3y, rad2);
        if (a == 0) {
          continue;
        }
      } else if (px < c4x && py > c4y) {
        a = circleTest(p, c4x, c4y, rad2);
        if (a == 0) {
          continue;
        }
      }

      a *= alpha;

      final m = mask?.getPixel(p.x, p.y).getChannelNormalized(maskChannel) ?? 1;
      final am = a * m;

      final pr = mix(p.r, color.r, am);
      final pg = mix(p.g, color.g, am);
      final pb = mix(p.b, color.b, am);
      final pa = p.a + (p.maxChannelValue - p.a) * am;

      p
        ..r = pr
        ..g = pg
        ..b = pb
        ..a = pa;
    }

    return src;
  }

  // If no blending is necessary, use a faster fill method.
  if (!alphaBlend || (alpha == 1 && mask == null)) {
    final iter = src.getRange(xx0, yy0, ww, hh);
    while (iter.moveNext()) {
      iter.current.set(color);
    }
  } else {
    final iter = src.getRange(xx0, yy0, ww, hh);
    while (iter.moveNext()) {
      final p = iter.current;
      final m = mask?.getPixel(p.x, p.y).getChannelNormalized(maskChannel) ?? 1;
      final am = alpha * m;
      p
        ..r = mix(p.r, color.r, am)
        ..g = mix(p.g, color.g, am)
        ..b = mix(p.b, color.b, am)
        ..a = p.a + (p.maxChannelValue - p.a) * am;
    }
  }

  return src;
}
