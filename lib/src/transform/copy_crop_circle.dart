import 'dart:math';

import '../image/image.dart';
import '../util/_circle_test.dart';
import '../util/_without_palette.dart';

/// Returns a square crop with a circular edge around ([centerX], [centerY]).
/// The default center is the image midpoint. [radius] defaults to half the
/// shorter side, rounded down. Enable [antialias] for a smooth edge and use
/// RGBA for transparency.
Image copyCropCircle(Image src,
    {int? radius, int? centerX, int? centerY, bool antialias = true}) {
  centerX ??= src.width ~/ 2;
  centerY ??= src.height ~/ 2;
  radius ??= min(src.width, src.height) ~/ 2;

  // Make sure center point is within the range of the src image
  centerX = centerX.clamp(0, src.width - 1);
  centerY = centerY.clamp(0, src.height - 1);
  if (radius < 1) {
    radius = min(src.width, src.height) ~/ 2;
  }

  final tlx = centerX - radius; //topLeft.x
  final tly = centerY - radius; //topLeft.y

  final wh = radius * 2;
  final radiusSqr = radius * radius;

  src = withoutLaterPalettes(src);
  if (src.hasPalette) {
    src = src.convert(format: src.palette!.format, numChannels: 4);
  }

  Image? firstFrame;
  final numFrames = src.numFrames;
  for (var i = 0; i < numFrames; ++i) {
    final frame = src.frames[i];
    // addFrame() copied first cropped frame, so later frames had duration of
    // first frame
    final dst =
        Image.fromResized(frame, width: wh, height: wh, noAnimation: true);
    firstFrame?.addFrame(dst);
    firstFrame ??= dst;

    final bg = frame.backgroundColor ?? src.backgroundColor;
    if (bg != null) {
      dst.clear(bg);
    }

    final dh = dst.height;
    final dw = radius * 2;
    for (var yi = 0, sy = tly; yi < dh; ++yi, ++sy) {
      for (var xi = 0, sx = tlx; xi < dw; ++xi, ++sx) {
        // getPixel threw RangeError for circle outside image
        if (sx < 0 || sy < 0 || sx >= frame.width || sy >= frame.height) {
          continue;
        }

        final p = frame.getPixel(sx, sy);
        final a =
            circleTest(p, centerX, centerY, radiusSqr, antialias: antialias);

        if (a != 1) {
          dst.getPixel(xi, yi).setRgba(p.r, p.g, p.b, p.a * a);
        } else {
          dst.setPixel(xi, yi, p);
        }
      }
    }
  }

  return firstFrame!;
}
