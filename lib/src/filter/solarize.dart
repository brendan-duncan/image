import 'dart:math' show min;

import '../image/image.dart';
import '../util/_without_palette.dart';

enum SolarizeMode { highlights, shadows }

/// Inverts selected RGB colors, then stretches the result. [mode] selects
/// green values above [threshold] for highlights or below it for shadows.
/// Alpha is unchanged.
/// Choose a threshold from 1 to 254 on the 8-bit scale.
///
/// Updates all frames in place and returns the result. Palette inputs may
/// return a converted image.
Image solarize(Image src,
    {required int threshold, SolarizeMode mode = SolarizeMode.highlights}) {
  final max = src.maxChannelValue;
  final thresholdRange = (max * (threshold / 255)).toInt();
  if (src.hasPalette) {
    src = withoutPalette(src);
  }
  for (final frame in src.frames) {
    if (src.hasPalette) {
      final p = frame.palette!;
      final numColors = p.numColors;
      for (var i = 0; i < numColors; ++i) {
        if (mode == SolarizeMode.highlights) {
          if (p.getGreen(i) > thresholdRange) {
            final r = max - p.getRed(i);
            final g = max - p.getGreen(i);
            final b = max - p.getBlue(i);
            p.setRgb(i, r, g, b);
          } else {
            final r = p.getRed(i);
            final g = p.getGreen(i);
            final b = p.getBlue(i);
            p.setRgb(i, r, g, b);
          }
        } else {
          if (p.getGreen(i) < thresholdRange) {
            final r = max - p.getRed(i);
            final g = max - p.getGreen(i);
            final b = max - p.getBlue(i);
            p.setRgb(i, r, g, b);
          } else {
            final r = p.getRed(i);
            final g = p.getGreen(i);
            final b = p.getBlue(i);
            p.setRgb(i, r, g, b);
          }
        }
      }
    } else {
      if (max != 0.0) {
        for (final p in frame) {
          // The g of a 1 channel image is always 0; its gray is r.
          final level = src.numChannels == 1 ? p.r : p.g;
          if (mode == SolarizeMode.highlights) {
            if (level > thresholdRange) {
              p
                ..r = max - p.r
                ..g = max - p.g
                ..b = max - p.b;
            } else {
              p
                ..r = p.r
                ..g = p.g
                ..b = p.b;
            }
          } else {
            if (level < thresholdRange) {
              p
                ..r = max - p.r
                ..g = max - p.g
                ..b = max - p.b;
            } else {
              p
                ..r = p.r
                ..g = p.g
                ..b = p.b;
            }
          }
        }
      }
    }
  }

  /// max value and zero are used to improve contrast
  const num a = 0;
  final num b = max;

  // The range of the colors, without alpha: channel 1 of a 2 channel image and
  // channel 3 of a 4 channel image.
  final numColorChannels = src.numChannels == 2 ? 1 : min(src.numChannels, 3);
  num mn = double.infinity;
  num mx = double.negativeInfinity;
  for (final p in src) {
    for (var c = 0; c < numColorChannels; ++c) {
      final v = p[c];
      if (v < mn) {
        mn = v;
      }
      if (v > mx) {
        mx = v;
      }
    }
  }

  if (mn == mx) {
    return src;
  }

  final fm = mn.toDouble();
  final fM = mx.toDouble();

  if (mn != a || mx != b) {
    for (final frame in src.frames) {
      for (final p in frame) {
        p
          ..r = (p.r - fm) / (fM - fm) * (b - a) + a
          ..g = (p.g - fm) / (fM - fm) * (b - a) + a
          ..b = (p.b - fm) / (fM - fm) * (b - a) + a;
      }
    }
  }

  return src;
}
