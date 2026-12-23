import '../color/channel.dart';
import '../image/image.dart';
import '../util/_without_palette.dart';
import '../util/math_util.dart';

/// Copies selected channels from [from] into [src]. [red],
/// [green], [blue] and [alpha] select the source for each output channel.
/// Omitted channels keep their values. Enable [scaled] for nearest-neighbor
/// scaling, otherwise [from] must cover the destination.
///
/// The [maskChannel] of [mask] controls local strength from 0 to 1.
///
/// Updates all frames in place and returns the result. Palette inputs may
/// return a converted image.
///
/// ```dart
/// final result = img.copyImageChannels(
///     image, from: image, red: img.Channel.blue);
/// ```
Image copyImageChannels(Image src,
    {required Image from,
    bool scaled = false,
    Channel? red,
    Channel? green,
    Channel? blue,
    Channel? alpha,
    Image? mask,
    Channel maskChannel = Channel.luminance}) {
  if (src.hasPalette) {
    src = withoutPalette(src);
  }
  final dx = from.width / src.width;
  final dy = from.height / src.height;
  final fromPixel = from.getPixel(0, 0);
  for (final frame in src.frames) {
    for (final p in frame) {
      if (scaled) {
        fromPixel.setPosition((p.x * dx).floor(), (p.y * dy).floor());
      } else {
        fromPixel.setPosition(p.x, p.y);
      }

      final r =
          red != null ? fromPixel.getChannelNormalized(red) : p.rNormalized;
      final g =
          green != null ? fromPixel.getChannelNormalized(green) : p.gNormalized;
      final b =
          blue != null ? fromPixel.getChannelNormalized(blue) : p.bNormalized;
      final a =
          alpha != null ? fromPixel.getChannelNormalized(alpha) : p.aNormalized;

      final msk = mask?.getPixel(p.x, p.y).getChannelNormalized(maskChannel);
      if (msk == null) {
        p
          ..rNormalized = r
          ..gNormalized = g
          ..bNormalized = b
          ..aNormalized = a;
      } else {
        p
          ..rNormalized = mix(p.rNormalized, r, msk)
          ..gNormalized = mix(p.gNormalized, g, msk)
          ..bNormalized = mix(p.bNormalized, b, msk)
          ..aNormalized = mix(p.aNormalized, a, msk);
      }
    }
  }
  return src;
}
