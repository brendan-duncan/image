import 'dart:math';
import 'dart:typed_data';

import '../image/image.dart';
import '../image/interpolation.dart';
import '../util/_linear_rgb.dart';
import '../util/_without_palette.dart';
import '_pixel_bytes.dart';

/// Rotates a copy of each frame by [angle] degrees clockwise. Negative angles
/// turn counterclockwise.
///
/// Right angles move pixels exactly. Other angles adjust the canvas size and
/// sample using [interpolation]. Palette images use nearest sampling. Enable
/// [linearBlend] to interpolate sRGB in linear light.
Image copyRotate(Image src,
    {required num angle,
    Interpolation interpolation = Interpolation.nearest,
    bool linearBlend = false}) {
  final num nAngle = angle % 360.0;
  src = withoutLaterPalettes(src);

  // You can't interpolate index pixels
  if (src.hasPalette) {
    interpolation = Interpolation.nearest;
  }

  // Rotations by a multiple of 90 degrees move pixels without blending them.
  if (linearBlend &&
      interpolation != Interpolation.nearest &&
      nAngle % 90.0 != 0.0) {
    return srgbCopy(
        copyRotate(linearRgbCopy(src),
            angle: angle, interpolation: interpolation),
        src.format);
  }

  // Optimized version for orthogonal angles.
  if ((nAngle % 90.0) == 0.0) {
    final iAngle = nAngle ~/ 90.0;
    switch (iAngle) {
      case 1: // 90 deg.
        return _rotate90(src);
      /**/
      case 2: // 180 deg.
        return _rotate180(src);
      case 3: // 270 deg.
        return _rotate270(src);
      default: // 0 deg.
        return Image.from(src);
    }
  }

  // Generic angle.
  final rad = nAngle * pi / 180.0;
  final ca = cos(rad);
  final sa = sin(rad);
  final ux = (src.width * ca).abs();
  final uy = (src.width * sa).abs();
  final vx = (src.height * sa).abs();
  final vy = (src.height * ca).abs();
  final w2 = 0.5 * src.width;
  final h2 = 0.5 * src.height;
  final dw2 = 0.5 * (ux + vx);
  final dh2 = 0.5 * (uy + vy);

  Image? firstFrame;
  final numFrames = src.numFrames;
  for (var i = 0; i < numFrames; ++i) {
    final frame = src.frames[i];
    // addFrame() copied first rotated frame, so later frames had duration
    // and palette of first frame: 20 of 21 frames of palette_remap.gif had
    // wrong colors
    final dst = Image.fromResized(frame,
        width: (ux + vx).toInt(), height: (uy + vy).toInt(), noAnimation: true);
    firstFrame?.addFrame(dst);
    firstFrame ??= dst;
    final bg = frame.backgroundColor ?? src.backgroundColor;
    if (bg != null) {
      dst.clear(bg);
    }

    for (final p in dst) {
      final x = p.x;
      final y = p.y;
      final x2 = w2 + (x - dw2) * ca + (y - dh2) * sa;
      final y2 = h2 - (x - dw2) * sa + (y - dh2) * ca;
      if (frame.isBoundsSafe(x2, y2)) {
        final c =
            frame.getPixelInterpolate(x2, y2, interpolation: interpolation);
        dst.setPixel(x, y, c);
      }
    }
  }

  return firstFrame!;
}

Image _rotate90(Image src) {
  Image? firstFrame;
  for (final frame in src.frames) {
    final dst = Image.fromResized(frame,
        width: frame.height, height: frame.width, noAnimation: true);
    firstFrame?.addFrame(dst);
    firstFrame ??= dst;
    final hm1 = frame.height - 1;
    final k = bytesPerPixel(frame);
    if (k > 0 && bytesPerPixel(dst) == k) {
      // dst (x, y) is frame (y, hm1 - x).
      final rowStep = -frame.width * k;
      final srcBytes = frame.toUint8List();
      final dstBytes = dst.toUint8List();
      for (var y = 0; y < dst.height; ++y) {
        _copyPixels(srcBytes, (hm1 * frame.width + y) * k, rowStep, dstBytes,
            y * dst.width * k, dst.width, k);
      }
      continue;
    }
    for (var y = 0; y < dst.height; ++y) {
      for (var x = 0; x < dst.width; ++x) {
        dst.setPixel(x, y, frame.getPixel(y, hm1 - x));
      }
    }
  }
  return firstFrame!;
}

Image _rotate180(Image src) {
  Image? firstFrame;
  for (final frame in src.frames) {
    final wm1 = frame.width - 1;
    final hm1 = frame.height - 1;
    final dst = Image.from(frame, noAnimation: true, noPixels: true);
    firstFrame?.addFrame(dst);
    firstFrame ??= dst;
    final k = bytesPerPixel(frame);
    if (k > 0 && bytesPerPixel(dst) == k) {
      // dst (x, y) is frame (wm1 - x, hm1 - y): the pixels in reverse order.
      final n = frame.width * frame.height;
      _copyPixels(
          frame.toUint8List(), (n - 1) * k, -k, dst.toUint8List(), 0, n, k);
      continue;
    }
    for (var y = 0; y < dst.height; ++y) {
      for (var x = 0; x < dst.width; ++x) {
        dst.setPixel(x, y, frame.getPixel(wm1 - x, hm1 - y));
      }
    }
  }
  return firstFrame!;
}

Image _rotate270(Image src) {
  Image? firstFrame;
  for (final frame in src.frames) {
    final wm1 = frame.width - 1;
    final dst = Image.fromResized(frame,
        width: frame.height, height: frame.width, noAnimation: true);
    firstFrame?.addFrame(dst);
    firstFrame ??= dst;
    final k = bytesPerPixel(frame);
    if (k > 0 && bytesPerPixel(dst) == k && frame.width == src.width) {
      // dst (x, y) is frame (wm1 - y, x).
      final rowStep = frame.width * k;
      final srcBytes = frame.toUint8List();
      final dstBytes = dst.toUint8List();
      for (var y = 0; y < dst.height; ++y) {
        _copyPixels(srcBytes, (wm1 - y) * k, rowStep, dstBytes,
            y * dst.width * k, dst.width, k);
      }
      continue;
    }
    for (var y = 0; y < dst.height; ++y) {
      for (var x = 0; x < dst.width; ++x) {
        dst.setPixel(x, y, frame.getPixel(wm1 - y, x));
      }
    }
  }
  return firstFrame!;
}

// Copies n k byte pixels from src, starting at byte offset si and stepping
// srcStep bytes per pixel, to consecutive pixels of dst starting at di.
void _copyPixels(
    Uint8List src, int si, int srcStep, Uint8List dst, int di, int n, int k) {
  for (var x = 0; x < n; ++x, si += srcStep) {
    for (var c = 0; c < k; ++c) {
      dst[di++] = src[si + c];
    }
  }
}
