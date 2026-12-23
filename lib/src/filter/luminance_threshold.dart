import 'dart:math';

import '../color/channel.dart';
import '../image/image.dart';
import '../util/_without_palette.dart';
import '../util/math_util.dart';

/// Separates light pixels from dark ones using brightness on a 0 to 1 scale.
/// Pixels below [threshold] become black and the rest become white. With
/// [outputColor] enabled, only pixels strictly above the cutoff keep their
/// color, and the rest become black.
///
/// [amount] blends the original (0) with the full effect (1). The
/// [maskChannel] of [mask] controls local strength from 0 to 1.
///
/// Updates all frames in place and returns the result. Palette inputs may
/// return a converted image.
///
/// ```dart
/// final result = img.luminanceThreshold(image, threshold: 0.4);
/// ```
Image luminanceThreshold(Image src,
    {num threshold = 0.5,
    bool outputColor = false,
    num amount = 1,
    Image? mask,
    Channel maskChannel = Channel.luminance}) {
  if (src.hasPalette) {
    src = withoutPalette(src);
  }
  for (final frame in src.frames) {
    for (final p in frame) {
      // Images with 1 or 2 channels are already grayscale.
      final y = p.length < 3
          ? p.rNormalized
          : 0.3 * p.rNormalized + 0.59 * p.gNormalized + 0.11 * p.bNormalized;
      if (outputColor) {
        final l = max(0, y - threshold);
        final sl = sign(l);
        final msk = mask?.getPixel(p.x, p.y).getChannelNormalized(maskChannel);
        final mx = (msk ?? 1) * amount;
        p
          ..r = mix(p.r, p.r * sl, mx)
          ..g = mix(p.g, p.g * sl, mx)
          ..b = mix(p.b, p.b * sl, mx);
      } else {
        final y2 = y < threshold ? 0 : p.maxChannelValue;
        final msk = mask?.getPixel(p.x, p.y).getChannelNormalized(maskChannel);
        final mx = (msk ?? 1) * amount;
        p
          ..r = mix(p.r, y2, mx)
          ..g = mix(p.g, y2, mx)
          ..b = mix(p.b, y2, mx);
      }
    }
  }
  return src;
}
