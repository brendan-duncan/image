import '../color/channel.dart';
import '../color/color.dart';
import '../image/image.dart';
import '../util/_without_palette.dart';
import '../util/math_util.dart';

/// Tints the midtones with [color] while preserving black and white. The
/// default tint is olive green.
///
/// [amount] blends the original (0) with the full effect (1). The
/// [maskChannel] of [mask] controls local strength from 0 to 1.
///
/// Updates all frames in place and returns the result. Palette inputs may
/// return a converted image.
Image monochrome(Image src,
    {Color? color,
    num amount = 1,
    Image? mask,
    Channel maskChannel = Channel.luminance}) {
  if (amount == 0) {
    return src;
  }
  if (src.hasPalette) {
    src = withoutPalette(src);
  }
  final nr = color?.rNormalized ?? 0.45;
  final ng = color?.gNormalized ?? 0.6;
  final nb = color?.bNormalized ?? 0.3;

  for (final frame in src.frames) {
    for (final p in frame) {
      final y = p.luminanceNormalized;

      final r = y < 0.5 ? (2 * y * nr) : 1 - 2 * (1 - y) * (1 - nr);
      final g = y < 0.5 ? (2 * y * ng) : 1 - 2 * (1 - y) * (1 - ng);
      final b = y < 0.5 ? (2 * y * nb) : 1 - 2 * (1 - y) * (1 - nb);
      final msk = mask?.getPixel(p.x, p.y).getChannelNormalized(maskChannel);
      final mx = (msk ?? 1) * amount;
      p
        ..r = mix(p.r, r * p.maxChannelValue, mx)
        ..g = mix(p.g, g * p.maxChannelValue, mx)
        ..b = mix(p.b, b * p.maxChannelValue, mx);
    }
  }

  return src;
}
