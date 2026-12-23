import 'dart:typed_data';

import '../image/image.dart';
import '_pixel_bytes.dart';

enum FlipDirection {
  /// Flip the image horizontally.
  horizontal,

  /// Flip the image vertically.
  vertical,

  /// Flip the image both horizontally and vertically.
  both
}

/// Mirrors every frame in place along [direction]. Use `copyFlip` to preserve
/// the source. Returns [src].
Image flip(Image src, {required FlipDirection direction}) {
  switch (direction) {
    case FlipDirection.horizontal:
      flipHorizontal(src);
      break;
    case FlipDirection.vertical:
      flipVertical(src);
      break;
    case FlipDirection.both:
      flipHorizontalVertical(src);
      break;
  }

  return src;
}

/// Mirrors all frames top to bottom. Modifies and returns [src].
Image flipVertical(Image src) {
  final numFrames = src.numFrames;
  for (var i = 0; i < numFrames; ++i) {
    final frame = src.frames[i];
    final w = frame.width;
    final h = frame.height;
    final h2 = h ~/ 2;
    if (frame.data != null) {
      // Rows are byte aligned, so swapping their bytes works for any format.
      final bytes = frame.toUint8List();
      final stride = frame.data!.rowStride;
      final tmp = Uint8List(stride);
      for (var y = 0, y2 = h - 1; y < h2; ++y, --y2) {
        final o1 = y * stride;
        final o2 = y2 * stride;
        tmp.setRange(0, stride, bytes, o1);
        bytes
          ..setRange(o1, o1 + stride, bytes, o2)
          ..setRange(o2, o2 + stride, tmp);
      }
      continue;
    }
    if (src.hasPalette) {
      for (var y = 0, y2 = h - 1; y < h2; ++y, --y2) {
        for (var x = 0; x < w; ++x) {
          final p1 = frame.getPixel(x, y);
          final p2 = frame.getPixel(x, y2);
          final t = p1.index;
          p1.index = p2.index;
          p2.index = t;
        }
      }
    } else {
      for (var y = 0, y2 = h - 1; y < h2; ++y, --y2) {
        for (var x = 0; x < w; ++x) {
          final p1 = frame.getPixel(x, y);
          final p2 = frame.getPixel(x, y2);
          var t = p1.r;
          p1.r = p2.r;
          p2.r = t;

          t = p1.g;
          p1.g = p2.g;
          p2.g = t;

          t = p1.b;
          p1.b = p2.b;
          p2.b = t;

          t = p1.a;
          p1.a = p2.a;
          p2.a = t;
        }
      }
    }
  }
  return src;
}

/// Mirrors all frames left to right. Modifies and returns [src].
Image flipHorizontal(Image src) {
  final numFrames = src.numFrames;
  for (var i = 0; i < numFrames; ++i) {
    final frame = src.frames[i];
    final w = frame.width;
    final h = frame.height;
    final w2 = w ~/ 2;
    final k = bytesPerPixel(frame);
    if (k > 0) {
      final bytes = frame.toUint8List();
      final stride = frame.data!.rowStride;
      for (var y = 0; y < h; ++y) {
        reversePixels(bytes, y * stride, w, k);
      }
      continue;
    }
    if (src.hasPalette) {
      for (var y = 0; y < h; ++y) {
        for (var x = 0, x2 = w - 1; x < w2; ++x, --x2) {
          final p1 = frame.getPixel(x, y);
          final p2 = frame.getPixel(x2, y);
          final t = p1.index;
          p1.index = p2.index;
          p2.index = t;
        }
      }
    } else {
      for (var y = 0; y < h; ++y) {
        for (var x = 0, x2 = w - 1; x < w2; ++x, --x2) {
          final p1 = frame.getPixel(x, y);
          final p2 = frame.getPixel(x2, y);
          var t = p1.r;
          p1.r = p2.r;
          p2.r = t;

          t = p1.g;
          p1.g = p2.g;
          p2.g = t;

          t = p1.b;
          p1.b = p2.b;
          p2.b = t;

          t = p1.a;
          p1.a = p2.a;
          p2.a = t;
        }
      }
    }
  }
  return src;
}

/// Mirrors all frames along both axes, equivalent to a 180-degree rotation.
/// Modifies and returns [src].
Image flipHorizontalVertical(Image src) {
  final numFrames = src.numFrames;
  for (var i = 0; i < numFrames; ++i) {
    final frame = src.frames[i];
    final w = frame.width;
    final h = frame.height;
    final k = bytesPerPixel(frame);
    if (k > 0) {
      // With tightly packed rows, this reverses the order of all the pixels.
      reversePixels(frame.toUint8List(), 0, w * h, k);
      continue;
    }

    if (frame.hasPalette) {
      // When the height is odd, the middle row (y == y2) is reversed in
      // place, so only its left half is swapped with its right half.
      for (var y = 0, y2 = h - 1; y <= y2; ++y, --y2) {
        final xEnd = y == y2 ? w ~/ 2 : w;
        for (var x = 0, x2 = w - 1; x < xEnd; ++x, --x2) {
          final p1 = frame.getPixel(x, y);
          final p2 = frame.getPixel(x2, y2);
          final t = p1.index;
          p1.index = p2.index;
          p2.index = t;
        }
      }
    } else {
      // When the height is odd, the middle row (y == y2) is reversed in
      // place, so only its left half is swapped with its right half.
      for (var y = 0, y2 = h - 1; y <= y2; ++y, --y2) {
        final xEnd = y == y2 ? w ~/ 2 : w;
        for (var x = 0, x2 = w - 1; x < xEnd; ++x, --x2) {
          final p1 = frame.getPixel(x, y);
          final p2 = frame.getPixel(x2, y2);
          var t = p1.r;
          p1.r = p2.r;
          p2.r = t;

          t = p1.g;
          p1.g = p2.g;
          p2.g = t;

          t = p1.b;
          p1.b = p2.b;
          p2.b = t;

          t = p1.a;
          p1.a = p2.a;
          p2.a = t;
        }
      }
    }
  }
  return src;
}
