import 'dart:math';

import '../color/channel.dart';
import '../image/image.dart';
import '../image/pixel.dart';
import '../transform/_pixel_bytes.dart';
import '../util/_without_palette.dart';
import '../util/math_util.dart';
import 'blend_mode.dart';
import 'draw_pixel.dart';

/// Draws the source rectangle at ([srcX], [srcY]) with size [srcW] by [srcH]
/// into the rectangle at ([dstX], [dstY]) with size [dstW] by [dstH].
///
/// Scales [src] by nearest sampling. [center] overrides the destination origin
/// using the source dimensions. Avoid overlapping regions when copying within
/// an image. [blend] defaults to alpha compositing. [linearBlend] blends sRGB
/// in linear light. [maskChannel] samples [mask] at destination coordinates,
/// or source coordinates for direct copies.
///
/// Modifies and returns [dst] unless blending requires conversion from a
/// palette, in which case the converted image is returned.
Image compositeImage(Image dst, Image src,
    {int? dstX,
    int? dstY,
    int? dstW,
    int? dstH,
    int? srcX,
    int? srcY,
    int? srcW,
    int? srcH,
    BlendMode blend = BlendMode.alpha,
    bool linearBlend = false,
    bool center = false,
    Image? mask,
    Channel maskChannel = Channel.luminance}) {
  dstX ??= 0;
  dstY ??= 0;
  srcX ??= 0;
  srcY ??= 0;
  srcW ??= src.width;
  srcH ??= src.height;
  dstW ??= (dst.width < src.width) ? dstW = dst.width : src.width;
  dstH ??= (dst.height < src.height) ? dst.height : src.height;

  if (center) {
    // if [src] is wider than [dst]
    var wdt = dst.width - src.width;
    if (wdt < 0) wdt = 0;
    dstX = wdt ~/ 2;
    // if [src] is higher than [dst]
    var height = dst.height - src.height;
    if (height < 0) height = 0;
    dstY = height ~/ 2;
  }

  if (blend != BlendMode.direct && dst.hasPalette) {
    dst = withoutPalette(dst);
  }

  final dy = srcH / dstH;
  final dx = srcW / dstW;
  final yCache = List<int>.generate(dstH, (y) => srcY! + (y * dy).toInt(),
      growable: false);
  final xCache = List<int>.generate(dstW, (x) => srcX! + (x * dx).toInt(),
      growable: false);

  if (blend == BlendMode.direct) {
    _directComposite(
        src, dst, dstX, dstY, dstW, dstH, xCache, yCache, mask, maskChannel);
  } else {
    _composite(src, dst, dstX, dstY, dstW, dstH, xCache, yCache, blend,
        linearBlend, mask, maskChannel);
  }

  return dst;
}

void _directComposite(
    Image src,
    Image dst,
    int dstX,
    int dstY,
    int dstW,
    int dstH,
    List<int> xCache,
    List<int> yCache,
    Image? mask,
    Channel maskChannel) {
  Pixel? p;
  final dw = dst.width;
  final dh = dst.height;
  if (mask != null) {
    for (var y = 0; y < dstH; ++y) {
      for (var x = 0; x < dstW; ++x) {
        final dx = dstX + x;
        final dy = dstY + y;
        if (dx >= dw || dy >= dh) {
          continue;
        }

        final sx = xCache[x];
        final sy = yCache[y];
        p = src.getPixel(sx, sy, p);
        final m = mask.getPixel(sx, sy).getChannelNormalized(maskChannel);
        if (m == 1) {
          dst.setPixel(dx, dy, p);
        } else {
          final dp = dst.getPixel(dx, dy);
          dp
            ..r = mix(dp.r, p.r, m)
            ..g = mix(dp.g, p.g, m)
            ..b = mix(dp.b, p.b, m)
            ..a = mix(dp.a, p.a, m);
        }
      }
    }
  } else {
    final k = bytesPerPixel(src);
    if (k > 0 &&
        bytesPerPixel(dst) == k &&
        src.format == dst.format &&
        src.hasPalette == dst.hasPalette &&
        dstX >= 0 &&
        dstY >= 0) {
      // Copy the bytes of each pixel.
      final s = src.toUint8List();
      final d = dst.toUint8List();
      final srcStride = src.data!.rowStride;
      final dstStride = dst.data!.rowStride;
      final w = min(dstW, dw - dstX);
      for (var y = 0; y < dstH && dstY + y < dh; ++y) {
        final srcRow = yCache[y] * srcStride;
        var di = (dstY + y) * dstStride + dstX * k;
        for (var x = 0; x < w; ++x) {
          final si = srcRow + xCache[x] * k;
          for (var c = 0; c < k; ++c) {
            d[di++] = s[si + c];
          }
        }
      }
      return;
    }
    for (var y = 0; y < dstH; ++y) {
      for (var x = 0; x < dstW; ++x) {
        final dx = dstX + x;
        final dy = dstY + y;
        if (dx >= dw || dy >= dh) {
          continue;
        }
        p = src.getPixel(xCache[x], yCache[y], p);
        dst.setPixel(dx, dy, p);
      }
    }
  }
}

void _composite(
    Image src,
    Image dst,
    int dstX,
    int dstY,
    int dstW,
    int dstH,
    List<int> xCache,
    List<int> yCache,
    BlendMode blend,
    bool linearBlend,
    Image? mask,
    Channel maskChannel) {
  Pixel? p;
  for (var y = 0; y < dstH; ++y) {
    for (var x = 0; x < dstW; ++x) {
      p = src.getPixel(xCache[x], yCache[y], p);
      drawPixel(dst, dstX + x, dstY + y, p,
          blend: blend,
          linearBlend: linearBlend,
          mask: mask,
          maskChannel: maskChannel);
    }
  }
}
