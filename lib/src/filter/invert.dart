import '../color/channel.dart';
import '../image/image.dart';
import '../util/_without_palette.dart';
import '../util/math_util.dart';

/// Creates a photographic negative by subtracting each RGB value from the
/// maximum channel value. Alpha stays unchanged.
///
/// The [maskChannel] of [mask] controls local strength from 0 to 1.
///
/// Updates all frames in place and returns the result. Palette inputs may
/// return a converted image.
Image invert(Image src,
    {Image? mask, Channel maskChannel = Channel.luminance}) {
  if (src.hasPalette) {
    src = withoutPalette(src);
  }
  final max = src.maxChannelValue;
  for (final frame in src.frames) {
    if (src.hasPalette) {
      final p = frame.palette!;
      final numColors = p.numColors;
      for (var i = 0; i < numColors; ++i) {
        final r = max - p.getRed(i);
        final g = max - p.getGreen(i);
        final b = max - p.getBlue(i);
        p.setRgb(i, r, g, b);
      }
    } else {
      if (max != 0.0) {
        for (final p in frame) {
          final msk =
              mask?.getPixel(p.x, p.y).getChannelNormalized(maskChannel);

          if (msk == null) {
            p
              ..r = max - p.r
              ..g = max - p.g
              ..b = max - p.b;
          } else {
            p
              ..r = mix(p.r, max - p.r, msk)
              ..g = mix(p.g, max - p.g, msk)
              ..b = mix(p.b, max - p.b, msk);
          }
        }
      }
    }
  }
  return src;
}
