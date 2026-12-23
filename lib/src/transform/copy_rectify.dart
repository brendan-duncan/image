import '../image/image.dart';
import '../image/interpolation.dart';
import '../util/_linear_rgb.dart';
import '../util/_without_palette.dart';
import '../util/point.dart';

/// Straightens a tilted rectangle by mapping [topLeft], [topRight],
/// [bottomLeft] and [bottomRight] in source pixels to the four output corners.
///
/// [interpolation] controls sampling. A supplied [toImage] sets the output
/// dimensions and is modified and returned. Otherwise a new image is created.
/// Sampling other than nearest expands palette frames to their colors.
/// [linearBlend] interpolates sRGB in linear light when sampling other than
/// nearest and the destination has no palette.
Image copyRectify(Image src,
    {required Point topLeft,
    required Point topRight,
    required Point bottomLeft,
    required Point bottomRight,
    Interpolation interpolation = Interpolation.nearest,
    Image? toImage,
    bool linearBlend = false}) {
  // You can't interpolate index pixels, so palette frames are converted for
  // non-nearest interpolation. Nearest copies indices, but a palette frame
  // after a first frame without one still has to be converted.
  src = interpolation == Interpolation.nearest
      ? withoutLaterPalettes(src)
      : withoutPalettes(src);
  if (linearBlend &&
      interpolation != Interpolation.nearest &&
      toImage?.hasPalette != true) {
    final linear = copyRectify(linearRgbCopy(src),
        topLeft: topLeft,
        topRight: topRight,
        bottomLeft: bottomLeft,
        bottomRight: bottomRight,
        interpolation: interpolation,
        toImage:
            toImage != null ? linearRgbCopy(toImage, noAnimation: true) : null);
    if (toImage == null) {
      return srgbCopy(linear, src.format);
    }
    // The first frame is written into toImage, and the others added to it.
    for (var i = 0; i < linear.numFrames; ++i) {
      final target = i == 0 ? toImage : toImage.addFrame();
      if (i > 0) {
        target.frameDuration = linear.frames[i].frameDuration;
      }

      writeSrgbFrame(linear.frames[i], target);
    }
    return toImage;
  }

  Image? firstFrame;
  for (final frame in src.frames) {
    // addFrame() copied first rectified frame, so later frames had duration
    // and palette of first frame
    final dst = firstFrame == null
        ? toImage ?? Image.from(frame, noAnimation: true)
        : toImage != null
            ? Image.from(toImage, noAnimation: true, noPixels: true)
            : Image.from(frame, noAnimation: true);

    if (firstFrame != null) {
      dst.frameDuration = frame.frameDuration;
      firstFrame.addFrame(dst);
    }
    firstFrame ??= dst;
    for (var y = 0; y < dst.height; ++y) {
      // A single row or column is taken from the middle.
      final v = dst.height > 1 ? y / (dst.height - 1) : 0.5;
      for (var x = 0; x < dst.width; ++x) {
        final u = dst.width > 1 ? x / (dst.width - 1) : 0.5;
        // bilinear interpolation
        final srcPixelCoord = topLeft * (1 - u) * (1 - v) +
            topRight * u * (1 - v) +
            bottomLeft * (1 - u) * v +
            bottomRight * u * v;

        final srcPixel = interpolation == Interpolation.nearest
            ? frame.getPixel(srcPixelCoord.xi, srcPixelCoord.yi)
            : frame.getPixelInterpolate(srcPixelCoord.x, srcPixelCoord.y,
                interpolation: interpolation);

        dst.setPixel(x, y, srcPixel);
      }
    }
  }

  return firstFrame!;
}
