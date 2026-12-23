import 'dart:math';
import 'dart:typed_data';

import '../color/channel.dart';
import '../color/format.dart';
import '../image/image.dart';
import '../util/_without_palette.dart';
import '../util/math_util.dart';
import '_rgb_lut.dart';

num? _lastContrast;
ContrastMode? _lastMode;
late Uint8List _contrast;

enum ContrastMode { proportional, scurve }

/// Changes the separation of dark and light tones. [contrast] of 100 keeps the
/// original, 80 softens it and 120 increases contrast. [mode] selects
/// proportional scaling or an S-shaped curve.
///
/// The [maskChannel] of [mask] controls local strength from 0 to 1.
///
/// Updates all frames in place and returns the result. Palette inputs may
/// return a converted image.
Image contrast(Image src,
    {required num contrast,
    Image? mask,
    Channel maskChannel = Channel.luminance,
    ContrastMode mode = ContrastMode.proportional}) {
  if (contrast == 100.0) {
    return src;
  }
  if (src.hasPalette) {
    src = withoutPalette(src);
  }
  // Maps a value on the 0-255 scale.
  final num Function(num) curve;
  if (mode == ContrastMode.proportional) {
    final c = (contrast / 100.0) * (contrast / 100.0);
    curve = (i) => ((((i / 255.0) - 0.5) * c) + 0.5) * 255.0;
  } else {
    /// 0.12 is an arbitrary adjustment to use 100 as mid point
    final c = (contrast / 100.0) - 0.12;
    curve = (i) => ((tan(((i / 128) - 1) * c) + 1.0) / 2.0) * 255.0;
  }

  if (contrast != _lastContrast || mode != _lastMode) {
    _lastContrast = contrast;
    _lastMode = mode;
    _contrast = Uint8List(256);
    for (var i = 0; i < 256; ++i) {
      _contrast[i] = curve(i).clamp(0, 255).toInt();
    }
  }

  // The table only covers 8-bit values, other formats are computed directly.
  final max = src.maxChannelValue;
  final isFloat = src.formatType == FormatType.float;
  num apply(num v) {
    if (src.format == Format.uint8) {
      return _contrast[v as int];
    }
    final result = (curve(v * 255 / max) * max / 255).clamp(0, max);
    return isFloat ? result : result.round();
  }

  for (final frame in src.frames) {
    if (mask == null &&
        frame.format == Format.uint8 &&
        frame.numChannels >= 3) {
      applyRgbLut(frame, _contrast, _contrast, _contrast);
      continue;
    }
    for (final p in frame) {
      final msk = mask?.getPixel(p.x, p.y).getChannelNormalized(maskChannel);
      if (msk == null) {
        p
          ..r = apply(p.r)
          ..g = apply(p.g)
          ..b = apply(p.b);
      } else {
        p
          ..r = mix(p.r, apply(p.r), msk)
          ..g = mix(p.g, apply(p.g), msk)
          ..b = mix(p.b, apply(p.b), msk);
      }
    }
  }

  return src;
}
