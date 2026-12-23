import 'dart:typed_data';

import '../image/image.dart';
import '../image/interpolation.dart';
import '../util/_circle_test.dart';
import '../util/_linear_rgb.dart';
import '../util/_without_palette.dart';
import '../util/image_exception.dart';
import '_resize_filtered.dart';

/// Returns a resized and square cropped copy of the [src] image of [size] size.
/// Every frame is cropped to the same size, even if their sizes are different,
/// such as those of an icon.
///
/// If [linearBlend] is true, the colors, taken as sRGB, are blended as linear
/// light, which is slower but keeps fine bright details, such as text or
/// highlights, from darkening as the image shrinks. It has no effect with
/// [Interpolation.nearest].
Image copyResizeCropSquare(Image src,
    {required int size,
    Interpolation interpolation = Interpolation.nearest,
    num radius = 0,
    bool antialias = false,
    bool linearBlend = false}) {
  if (size <= 0) {
    throw ImageException('Invalid size');
  }

  // Only resizing averages blocks of pixels.
  if (interpolation == Interpolation.average) {
    interpolation = Interpolation.linear;
  }

  // Rounded corners write RGBA values, not palette indices.
  src = radius > 0 ? withoutPalettes(src) : withoutLaterPalettes(src);
  if (linearBlend &&
      interpolation != Interpolation.nearest &&
      !src.hasPalette) {
    return srgbCopy(
        copyResizeCropSquare(linearRgbCopy(src),
            size: size,
            interpolation: interpolation,
            radius: radius,
            antialias: antialias),
        src.format);
  }

  // You can't interpolate index pixels
  if (src.hasPalette) {
    interpolation = Interpolation.nearest;
  }

  Image? firstFrame;
  for (final frame in src.frames) {
    // Frames can have different sizes, such as those of an icon.
    var height = size;
    var width = size;
    if (frame.width < frame.height) {
      height = (size * (frame.height / frame.width)).toInt();
    } else if (frame.width > frame.height) {
      width = (size * (frame.width / frame.height)).toInt();
    }

    final dy = frame.height / height;
    final dx = frame.width / width;

    final xOffset = (width - size) ~/ 2;
    final yOffset = (height - size) ~/ 2;

    final scaleX =
        interpolation == Interpolation.nearest ? Int32List(size) : null;

    if (scaleX != null) {
      for (var x = 0; x < size; ++x) {
        scaleX[x] = ((x + xOffset) * dx).toInt();
      }
    }

    // addFrame() copied first cropped frame, so later frames had duration
    // and palette of first frame
    final dst =
        Image.fromResized(frame, width: size, height: size, noAnimation: true);
    firstFrame?.addFrame(dst);
    firstFrame ??= dst;

    final isFiltered = usesFilteredResize(interpolation, dx, dy);
    if (isFiltered) {
      resizeFiltered(frame, dst, interpolation, 0, 0, size, size, dx, dy,
          srcX: xOffset * dx, srcY: yOffset * dy);
    }

    // Rounded corners
    if (radius > 0) {
      final rad = radius.round();
      final rad2 = rad * rad;
      const x1 = 0;
      const y1 = 0;
      final x2 = size - 1;
      final y2 = size - 1;
      final c1x = x1 + rad - 1;
      final c1y = y1 + rad - 1;
      final c2x = x2 - rad + 1;
      final c2y = y1 + rad - 1;
      final c3x = x2 - rad + 1;
      final c3y = y2 - rad + 1;
      final c4x = x1 + rad - 1;
      final c4y = y2 - rad + 1;

      final iter = dst.getRange(x1, y1, size, size);
      while (iter.moveNext()) {
        final p = iter.current;
        final px = p.x;
        final py = p.y;

        num a = 1;
        if (px < c1x && py < c1y) {
          a = circleTest(p, c1x, c1y, rad2, antialias: antialias);
          if (a == 0) {
            p.setRgba(0, 0, 0, 0);
            continue;
          }
        } else if (px > c2x && py < c2y) {
          a = circleTest(p, c2x, c2y, rad2, antialias: antialias);
          if (a == 0) {
            p.setRgba(0, 0, 0, 0);
            continue;
          }
        } else if (px > c3x && py > c3y) {
          a = circleTest(p, c3x, c3y, rad2, antialias: antialias);
          if (a == 0) {
            p.setRgba(0, 0, 0, 0);
            continue;
          }
        } else if (px < c4x && py > c4y) {
          a = circleTest(p, c4x, c4y, rad2, antialias: antialias);
          if (a == 0) {
            p.setRgba(0, 0, 0, 0);
            continue;
          }
        }

        if (isFiltered) {
          p.a *= a;
        } else if (interpolation == Interpolation.nearest) {
          final sy = ((p.y + yOffset) * dy).toInt();
          final sp = frame.getPixel(scaleX![p.x], sy);
          p.setRgba(sp.r, sp.g, sp.b, sp.a * a);
        } else {
          final x = (p.x + xOffset) * dx;
          final y = (p.y + yOffset) * dy;
          final sp =
              frame.getPixelInterpolate(x, y, interpolation: interpolation);
          final spa = sp.a * a;
          p.setRgba(sp.r, sp.g, sp.b, spa);
        }
      }

      continue;
    }

    if (isFiltered) {
      continue;
    }

    if (interpolation == Interpolation.nearest) {
      for (var y = 0; y < size; ++y) {
        final y2 = ((y + yOffset) * dy).toInt();
        for (var x = 0; x < size; ++x) {
          dst.setPixel(x, y, frame.getPixel(scaleX![x], y2));
        }
      }
    } else {
      for (final p in dst) {
        final x = (p.x + xOffset) * dx;
        final y = (p.y + yOffset) * dy;
        p.set(frame.getPixelInterpolate(x, y, interpolation: interpolation));
      }
    }
  }

  return firstFrame!;
}
