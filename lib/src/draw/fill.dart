import '../color/channel.dart';
import '../color/color.dart';
import '../image/image.dart';
import '../util/_fill_color.dart';
import '../util/math_util.dart';

/// Replaces pixels with [color], including its alpha.
///
/// The [maskChannel] of [mask] controls local strength when blending. Modifies
/// and returns [image].
Image fill(Image image,
    {required Color color,
    Image? mask,
    Channel maskChannel = Channel.luminance}) {
  if (mask == null) {
    return image..clear(color);
  }

  color = fillColor(image, color);
  for (final p in image) {
    final maskValue = mask.getPixel(p.x, p.y).getChannelNormalized(maskChannel);
    p
      ..r = mix(p.r, color.r, maskValue)
      ..g = mix(p.g, color.g, maskValue)
      ..b = mix(p.b, color.b, maskValue)
      ..a = mix(p.a, color.a, maskValue);
  }

  return image;
}
