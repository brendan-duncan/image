import 'dart:math';
import 'dart:typed_data';

import '../image/image.dart';
import '../util/_without_palette.dart';
import '../util/image_exception.dart';

/// Returns a copy of [src] cropped to a squircle, the rounded square used for
/// app icons.
///
/// The result is [size] x [size] pixels, centered at [centerX] and [centerY].
/// [size] defaults to the shorter side of the image, and the center to the
/// center of the image. Pixels outside the squircle are transparent, which
/// needs an image with an alpha channel. They're black otherwise.
///
/// [exponent] is the shape of the corners, from the superellipse
/// |x|^n + |y|^n = 1. 2 is a circle, and the corners get squarer as it
/// increases.
///
/// [antialias] smooths the boundary. A nonpositive [size] or [exponent] throws
/// `ImageException`.
Image copyCropSquircle(Image src,
    {int? size,
    int? centerX,
    int? centerY,
    num exponent = 5,
    bool antialias = true}) {
  size ??= min(src.width, src.height);
  if (size < 1) {
    throw ImageException('Invalid size');
  }
  if (!(exponent > 0)) {
    throw ImageException('Invalid exponent');
  }

  final left = centerX == null ? (src.width - size) ~/ 2 : centerX - size ~/ 2;
  final top = centerY == null ? (src.height - size) ~/ 2 : centerY - size ~/ 2;

  src = withoutLaterPalettes(src);
  if (src.hasPalette) {
    src = src.convert(format: src.palette!.format, numChannels: 4);
  }

  // The shape is the same along both axes, so the terms of its equation are
  // shared by the rows and columns of the samples.
  final samples = antialias ? 8 : 1;
  final terms = Float64List(size * samples);
  for (var i = 0; i < terms.length; ++i) {
    final v = (2 * i + 1) / terms.length - 1;
    terms[i] = pow(v.abs(), exponent).toDouble();
  }

  // The part of the pixel inside the shape.
  double coverage(int x, int y) {
    final x1 = x * samples;
    final y1 = y * samples;
    final x2 = x1 + samples - 1;
    final y2 = y1 + samples - 1;
    if (max(terms[x1], terms[x2]) + max(terms[y1], terms[y2]) <= 1) {
      return 1;
    }
    var count = 0;
    for (var sy = y1; sy <= y2; ++sy) {
      for (var sx = x1; sx <= x2; ++sx) {
        if (terms[sx] + terms[sy] <= 1) {
          ++count;
        }
      }
    }
    return count / (samples * samples);
  }

  Image? firstFrame;
  for (final frame in src.frames) {
    final dst =
        Image.fromResized(frame, width: size, height: size, noAnimation: true);
    firstFrame?.addFrame(dst);
    firstFrame ??= dst;

    for (final p in dst) {
      final x = left + p.x;
      final y = top + p.y;
      if (x < 0 || y < 0 || x >= frame.width || y >= frame.height) {
        continue;
      }
      final a = coverage(p.x, p.y);
      if (a == 0) {
        continue;
      }
      final sp = frame.getPixel(x, y);
      p.set(sp);
      if (a != 1) {
        p.a = sp.a * a;
      }
    }
  }

  return firstFrame!;
}
