import '../color/channel.dart';
import '../image/image.dart';
import 'convolution.dart';

/// Makes edges look raised by shading opposite sides of changes in brightness.
///
/// [amount] blends the original (0) with the full effect (1). The
/// [maskChannel] of [mask] controls local strength from 0 to 1.
///
/// Updates all frames in place and returns the result. Palette inputs may
/// return a converted image.
Image emboss(Image src,
    {num amount = 1, Image? mask, Channel maskChannel = Channel.luminance}) {
  const filter = [1.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -1.5];
  // Mid-gray is 127 of 255, scaled to the bit depth of the image.
  return convolution(src,
      filter: filter,
      div: 1,
      offset: 127 * (src.hasPalette ? 255 : src.maxChannelValue) / 255,
      amount: amount,
      mask: mask,
      maskChannel: maskChannel);
}
