import '../color/channel.dart';
import '../color/color.dart';
import '../draw/draw_line.dart';
import '../draw/draw_pixel.dart';
import '../image/image.dart';
import '../util/point.dart';
import 'blend_mode.dart';

/// Outlines the closed path through [vertices] in [color]. Use [thickness] for
/// the line width in pixels and [antialias] for smoother edges.
///
/// [blend] selects how colors combine. [linearBlend] blends sRGB in linear
/// light. The [maskChannel] of [mask] controls local strength when blending.
/// Modifies and returns [src].
Image drawPolygon(Image src,
    {required List<Point> vertices,
    required Color color,
    bool antialias = false,
    num thickness = 1,
    BlendMode blend = BlendMode.alpha,
    bool linearBlend = false,
    Image? mask,
    Channel maskChannel = Channel.luminance}) {
  if (blend == BlendMode.alpha && color.a == 0) {
    return src;
  }

  final numVertices = vertices.length;

  if (numVertices == 0) {
    return src;
  }

  if (numVertices == 1) {
    return drawPixel(src, vertices[0].xi, vertices[0].yi, color,
        blend: blend,
        linearBlend: linearBlend,
        mask: mask,
        maskChannel: maskChannel);
  }

  if (numVertices == 2) {
    return drawLine(src,
        x1: vertices[0].xi,
        y1: vertices[0].yi,
        x2: vertices[1].xi,
        y2: vertices[1].yi,
        color: color,
        antialias: antialias,
        thickness: thickness,
        blend: blend,
        linearBlend: linearBlend,
        mask: mask,
        maskChannel: maskChannel);
  }

  for (var i = 0; i < numVertices - 1; ++i) {
    drawLine(src,
        x1: vertices[i].xi,
        y1: vertices[i].yi,
        x2: vertices[i + 1].xi,
        y2: vertices[i + 1].yi,
        color: color,
        antialias: antialias,
        thickness: thickness,
        blend: blend,
        linearBlend: linearBlend,
        mask: mask,
        maskChannel: maskChannel);
  }

  drawLine(src,
      x1: vertices[numVertices - 1].xi,
      y1: vertices[numVertices - 1].yi,
      x2: vertices[0].xi,
      y2: vertices[0].yi,
      color: color,
      antialias: antialias,
      thickness: thickness,
      blend: blend,
      linearBlend: linearBlend,
      mask: mask,
      maskChannel: maskChannel);

  return src;
}
