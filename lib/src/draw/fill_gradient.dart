import 'dart:math';

import '../color/channel.dart';
import '../color/color.dart';
import '../color/format.dart';
import '../image/image.dart';
import '../util/image_exception.dart';
import '../util/math_util.dart';

/// Fill the [image] with a linear gradient of [colors], from the first color at
/// [x1],[y1] to the last color at [x2],[y2]. Pixels before the start or past
/// the end get the first or last color.
///
/// The [colors] are spaced evenly, unless [stops] gives the position of each
/// one, from 0 (the start) to 1 (the end), in ascending order. They can be in
/// any format, and are scaled to the format of the [image].
///
/// The pixels are replaced, including their alpha, unless a [mask] is given to
/// mix them with the gradient. A gradient is itself useful as a mask.
///
/// Use [maskChannel] to choose the strength channel. Returns the modified
/// [image]. Empty colors, mismatched lengths or descending stops throw
/// [ArgumentError]. Palette images throw [ImageException].
Image fillLinearGradient(Image image,
    {required num x1,
    required num y1,
    required num x2,
    required num y2,
    required List<Color> colors,
    List<num>? stops,
    Image? mask,
    Channel maskChannel = Channel.luminance}) {
  final dx = x2 - x1;
  final dy = y2 - y1;
  final length2 = dx * dx + dy * dy;
  return _fillGradient(
      image,
      colors,
      stops,
      mask,
      maskChannel,
      // A gradient without a length is all past its end.
      (x, y) => length2 == 0 ? 1 : ((x - x1) * dx + (y - y1) * dy) / length2);
}

/// Fill the [image] with a radial gradient of [colors], from the first color at
/// the center [x],[y] to the last color at a distance of [radius]. Pixels
/// farther away get the last color.
///
/// The [colors] are spaced evenly, unless [stops] gives the position of each
/// one, from 0 (the center) to 1 (the [radius]), in ascending order. They can
/// be in any format, and are scaled to the format of the [image].
///
/// The pixels are replaced, including their alpha, unless a [mask] is given to
/// mix them with the gradient. A gradient is itself useful as a mask.
///
/// Use [maskChannel] to choose the strength channel. Returns the modified
/// [image]. Empty colors, mismatched lengths or descending stops throw
/// [ArgumentError]. Palette images throw [ImageException].
Image fillRadialGradient(Image image,
        {required num x,
        required num y,
        required num radius,
        required List<Color> colors,
        List<num>? stops,
        Image? mask,
        Channel maskChannel = Channel.luminance}) =>
    _fillGradient(image, colors, stops, mask, maskChannel, (px, py) {
      final dx = px - x;
      final dy = py - y;
      return radius <= 0 ? 1 : sqrt(dx * dx + dy * dy) / radius;
    });

/// Fills [image] with the color at the [position] of each pixel along the
/// gradient, from 0 to 1.
Image _fillGradient(Image image, List<Color> colors, List<num>? stops,
    Image? mask, Channel maskChannel, num Function(int x, int y) position) {
  if (colors.isEmpty) {
    throw ArgumentError.value(colors, 'colors', 'Must not be empty');
  }
  if (stops != null) {
    if (stops.length != colors.length) {
      throw ArgumentError.value(
          stops, 'stops', 'Must have the same length as colors');
    }
    for (var i = 1; i < stops.length; ++i) {
      if (stops[i] < stops[i - 1]) {
        throw ArgumentError.value(stops, 'stops', 'Must be in ascending order');
      }
    }
  }
  if (image.hasPalette) {
    throw ImageException('Cannot fill a palette image with a gradient');
  }

  final last = colors.length - 1;
  final offsets =
      stops ?? List<num>.generate(last + 1, (i) => last == 0 ? 0 : i / last);

  // The colors in the range of the image's format.
  final scale = image.maxChannelValue;
  final values = [
    for (final c in colors)
      [
        c.rNormalized * scale,
        c.gNormalized * scale,
        c.bNormalized * scale,
        c.aNormalized * scale
      ]
  ];
  // Setting an integer channel truncates, so round to the nearest value.
  final round = image.formatType != FormatType.float;

  final color = <num>[0, 0, 0, 0];
  for (final p in image) {
    final t = position(p.x, p.y);
    // Find the last stop at or before t.
    var i = last;
    while (i >= 0 && offsets[i] > t) {
      --i;
    }
    if (i < 0 || i == last) {
      color.setAll(0, values[max(i, 0)]);
    } else {
      final a = (t - offsets[i]) / (offsets[i + 1] - offsets[i]);
      for (var c = 0; c < 4; ++c) {
        color[c] = mix(values[i][c], values[i + 1][c], a);
      }
    }

    if (mask != null) {
      final m = mask.getPixel(p.x, p.y).getChannelNormalized(maskChannel);
      color
        ..[0] = mix(p.r, color[0], m)
        ..[1] = mix(p.g, color[1], m)
        ..[2] = mix(p.b, color[2], m)
        ..[3] = mix(p.a, color[3], m);
    }

    if (round) {
      for (var c = 0; c < 4; ++c) {
        color[c] = color[c].round();
      }
    }

    p
      ..r = color[0]
      ..g = color[1]
      ..b = color[2]
      ..a = color[3];
  }

  return image;
}
