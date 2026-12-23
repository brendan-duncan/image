import '../color/channel.dart';
import '../color/color.dart';
import '../image/image.dart';
import '_calculate_circumference.dart';
import '_draw_antialias_circle.dart';
import 'blend_mode.dart';
import 'draw_pixel.dart';

/// Outlines a circle centered at ([x], [y]) with [radius] pixels in [color].
/// Enable [antialias] to smooth its edge.
///
/// [blend] selects how colors combine. [linearBlend] blends sRGB in linear
/// light. The [maskChannel] of [mask] controls local strength when blending.
/// Modifies and returns [image].
Image drawCircle(Image image,
    {required int x,
    required int y,
    required int radius,
    required Color color,
    bool antialias = false,
    BlendMode blend = BlendMode.alpha,
    bool linearBlend = false,
    Image? mask,
    Channel maskChannel = Channel.luminance}) {
  if (antialias) {
    return drawAntialiasCircle(image,
        x: x,
        y: y,
        radius: radius,
        color: color,
        blend: blend,
        linearBlend: linearBlend,
        mask: mask,
        maskChannel: maskChannel);
  }

  final points = calculateCircumference(image, x, y, radius);
  for (final pt in points) {
    drawPixel(image, pt.xi, pt.yi, color,
        blend: blend,
        linearBlend: linearBlend,
        mask: mask,
        maskChannel: maskChannel);
  }
  return image;
}
