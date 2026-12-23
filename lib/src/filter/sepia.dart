import '../color/channel.dart';
import '../image/image.dart';
import '../util/_without_palette.dart';

/// Gives the image the warm brown tint of an old photograph.
///
/// [amount] blends the original (0) with the full effect (1). The
/// [maskChannel] of [mask] controls local strength from 0 to 1.
///
/// Updates all frames in place and returns the result. Palette inputs may
/// return a converted image.
Image sepia(Image src,
    {num amount = 1, Image? mask, Channel maskChannel = Channel.luminance}) {
  if (amount == 0) {
    return src;
  }
  if (src.hasPalette) {
    src = withoutPalette(src);
  }
  for (final frame in src.frames) {
    for (final p in frame) {
      final r = p.rNormalized;
      final g = p.gNormalized;
      final b = p.bNormalized;
      final y = p.luminanceNormalized;
      final msk = mask?.getPixel(p.x, p.y).getChannelNormalized(maskChannel);
      final mx = (msk ?? 1) * amount;
      p
        ..rNormalized = (mx * (y + 0.15)) + ((1.0 - mx) * r)
        ..gNormalized = (mx * (y + 0.07)) + ((1.0 - mx) * g)
        ..bNormalized = (mx * (y - 0.12)) + ((1.0 - mx) * b);
    }
  }

  return src;
}
