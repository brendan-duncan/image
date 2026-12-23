import '../color/channel.dart';
import '../image/image.dart';
import '../image/interpolation.dart';
import '../util/_linear_rgb.dart';
import '../util/_without_palette.dart';
import '../util/math_util.dart';
import '_frame_copy.dart';

/// Applies, or corrects, the radial distortion of a lens.
///
/// A pixel at distance r from the center gets the color found at
/// r * (1 + [k1] * r^2 + [k2] * r^4) / [zoom], where r is 1 at half the
/// diagonal of the image. Positive values give barrel distortion, which bends
/// straight lines outward, and negative values give pincushion distortion,
/// which bends them inward. Values with different signs give mustache
/// distortion.
///
/// [centerX] and [centerY] default to the center of the image.
///
/// Pixels that come from outside the image are transparent, or black without
/// an alpha channel. [zoom] magnifies the result, and 1 + [k1] + [k2] keeps the
/// corners of the image in the corners.
///
/// If [linearBlend] is true, the colors, taken as sRGB, are interpolated as
/// linear light, which is slower but keeps fine bright details from
/// darkening. It has no effect with [Interpolation.nearest].
///
/// [interpolation] selects how to sample between pixels.
///
/// The [maskChannel] of [mask] controls local strength from 0 to 1.
///
/// Updates all frames in place and returns the result. Palette inputs may
/// return a converted image.
Image barrelDistortion(Image src,
    {num k1 = 0.2,
    num k2 = 0,
    num zoom = 1,
    num? centerX,
    num? centerY,
    Interpolation interpolation = Interpolation.nearest,
    bool linearBlend = false,
    Image? mask,
    Channel maskChannel = Channel.luminance}) {
  src = withoutPalettes(src);
  if (linearBlend && interpolation != Interpolation.nearest) {
    return filterLinear(
        src,
        (linear) => barrelDistortion(linear,
            k1: k1,
            k2: k2,
            zoom: zoom,
            centerX: centerX,
            centerY: centerY,
            interpolation: interpolation,
            mask: mask,
            maskChannel: maskChannel));
  }

  Image? scratch;
  for (final frame in src.frames) {
    final orig = scratch = copyFrameReusing(frame, scratch);
    final w = frame.width;
    final h = frame.height;
    final cx = centerX ?? (w - 1) / 2;
    final cy = centerY ?? (h - 1) / 2;
    final invRadiusSqr = 4 / (w * w + h * h);
    for (final p in frame) {
      final dx = p.x - cx;
      final dy = p.y - cy;
      final r2 = (dx * dx + dy * dy) * invRadiusSqr;
      final scale = (1 + r2 * (k1 + r2 * k2)) / zoom;
      num x = cx + dx * scale;
      num y = cy + dy * scale;

      final msk =
          mask?.getPixel(p.x, p.y).getChannelNormalized(maskChannel) ?? 1;

      // Pixels cover half a pixel on each side of their center.
      if (!(x >= -0.5 && y >= -0.5 && x < w - 0.5 && y < h - 0.5)) {
        p.setRgba(mix(p.r, 0, msk), mix(p.g, 0, msk), mix(p.b, 0, msk),
            mix(p.a, 0, msk));
        continue;
      }
      x = x.clamp(0, w - 1);
      y = y.clamp(0, h - 1);
      if (interpolation == Interpolation.nearest) {
        x = x.round();
        y = y.round();
      }

      final p2 = orig.getPixelInterpolate(x, y, interpolation: interpolation);
      if (msk == 1) {
        p.set(p2);
      } else {
        p.setRgba(mix(p.r, p2.r, msk), mix(p.g, p2.g, msk), mix(p.b, p2.b, msk),
            mix(p.a, p2.a, msk));
      }
    }
  }
  return src;
}
