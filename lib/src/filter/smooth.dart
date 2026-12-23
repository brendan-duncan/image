import '../color/channel.dart';
import '../image/image.dart';
import '../util/_linear_rgb.dart';
import 'convolution.dart';

/// Averages each pixel with its eight neighbors. [weight] gives the center
/// pixel its relative influence. Use 1 for an even average or a larger value
/// to retain more detail. Avoid -8, which makes the divisor zero.
///
/// Enable [linearBlend] to average sRGB colors in linear light.
///
/// The [maskChannel] of [mask] controls local strength from 0 to 1.
///
/// Updates all frames in place and returns the result. Palette inputs may
/// return a converted image.
Image smooth(Image src,
    {required num weight,
    bool linearBlend = false,
    Image? mask,
    Channel maskChannel = Channel.luminance}) {
  if (linearBlend) {
    return filterLinear(
        src,
        (linear) => smooth(linear,
            weight: weight, mask: mask, maskChannel: maskChannel));
  }
  final filter = [1.0, 1.0, 1.0, 1.0, weight.toDouble(), 1.0, 1.0, 1.0, 1.0];
  return convolution(src,
      filter: filter,
      div: weight + 8,
      offset: 0,
      mask: mask,
      maskChannel: maskChannel);
}
