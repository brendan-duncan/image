import 'dart:math';

import '../color/channel.dart';
import '../color/format.dart';
import '../image/image.dart';
import '../image/pixel.dart';
import '../util/color_util.dart';
import '../util/math_util.dart';

enum HistogramEqualizeMode { grayscale, color }

/// Spread the histogram of the input image into a relatively linear cumulative
/// distribution.
///
/// The output dynamic range can be specified by setting [outputRangeMin] or
/// [outputRangeMax]. By default, the output range is set to
/// zero through `maxChannelValue`. Out-of-range bounds are clamped.
///
/// The [mode] argument specifies whether the transformation operates in
/// `grayscale` or `color` mode. In `grayscale` mode, the histogram is spread
/// based on pixel luminance. In `color` mode, pixels are first transformed to
/// HSL space, stretched along the L dimension, and then converted back to RGB
/// space to preserve color accuracy.
///
/// Note: This function only works with discrete intensity levels and images
/// with 3 or more channels. Any floating-point image will be converted to
/// [Format.uint8] internally. If you need higher precision than 256 intensity
/// levels, convert your input image to a higher-precision format (e.g.
/// [Format.uint16] or [Format.uint32]) before calling this function.
///
/// The [maskChannel] of [mask] controls local strength from 0 to 1.
///
/// Processes each frame in place when possible. Keep the returned image
/// because palette, float and grayscale inputs can require conversion.
Image histogramEqualization(Image src,
    {HistogramEqualizeMode mode = HistogramEqualizeMode.grayscale,
    num? outputRangeMin,
    num? outputRangeMax,
    Image? mask,
    Channel maskChannel = Channel.luminance}) {
  if (src.hasPalette) {
    src = src.convert(
        format: src.palette!.format, numChannels: max(src.numChannels, 3));
  }
  // The algorithm only works with discrete intensity levels at the moment.
  if (src.formatType == FormatType.float) {
    src =
        src.convert(format: Format.uint8, numChannels: max(src.numChannels, 3));
  }
  // The result is always an RGB(A) image.
  if (src.numChannels < 3) {
    src = src.convert(numChannels: 3);
  }

  outputRangeMin = min(max(0, outputRangeMin ?? 0), src.maxChannelValue);
  outputRangeMax =
      min(max(0, outputRangeMax ?? src.maxChannelValue), src.maxChannelValue);

  // At most 65536 bins, so 32-bit images don't need billions of them.
  final maxBin = min(src.maxChannelValue.ceil(), 0xffff);
  final scale = maxBin / src.maxChannelValue;
  final minOutputBin = outputRangeMin * scale;
  final maxOutputBin = outputRangeMax * scale;

  for (final frame in src.frames) {
    // Take histogram
    final List<num> H =
        List<num>.generate(maxBin + 1, (_) => 0, growable: false);

    num validPixelCounts = 0;
    for (final p in frame) {
      if ((src.hasAlpha) && (p.a == 0)) {
        continue;
      }
      final l = mode == HistogramEqualizeMode.grayscale
          ? p.luminance
          : _pixelToHsl(p)[2] * src.maxChannelValue;
      H[(l * scale).round().clamp(0, maxBin)]++;
      validPixelCounts++;
    }
    if (validPixelCounts == 0) continue;

    final double numPixelPerBin =
        validPixelCounts / (maxOutputBin - minOutputBin + 1);
    final List<num> Hmap =
        List<num>.generate(maxBin + 1, (x) => x, growable: false);
    num pCounter = 0;
    // works out a new mapping from scanning the darkest up to mid luminance
    for (var l = 0; l < H.length / 2; ++l) {
      Hmap[l] = (pCounter / numPixelPerBin).round() + minOutputBin;
      pCounter += H[l];
    }

    pCounter = 0;
    // works out a new mapping from scanning the brightest down to mid luminance
    for (var l = H.length - 1; l >= H.length / 2; --l) {
      Hmap[l] = maxOutputBin - (pCounter ~/ numPixelPerBin).round();
      pCounter += H[l];
    }

    // produce output
    _applyHistogramTransform(frame, Hmap, mode, src.maxChannelValue, scale,
        mask: mask, maskChannel: maskChannel);
  }

  return src;
}

/// Linearly stretch the histogram of the input image to span the available
/// dynamic range. This function finds the low and high bounds of the histogram
/// and rescales intensity levels linearly as follows:
/// `I_out = (I_in - Low) * (Out_max - Out_min) / (High - Low) + Out_min`
///
/// The [stretchClipRatio] parameter controls how many intensity levels at both
/// ends of the histogram are ignored. By default, [stretchClipRatio] is set to
/// `0.015`, meaning that pixels with intensities below the 1.5th percentile or
/// above the 98.5th percentile are clipped and mapped to the corresponding
/// ends of the output dynamic range.
///
/// The output dynamic range can be specified by setting [outputRangeMin] or
/// [outputRangeMax]. By default, the output range is set to
/// zero through `maxChannelValue`. Out-of-range bounds are clamped.
///
/// The [mode] argument specifies whether the transformation operates in
/// `grayscale` or `color` mode. In `grayscale` mode, the histogram is spread
/// based on pixel luminance. In `color` mode, pixels are first transformed to
/// HSL space, stretched along the L dimension, and then converted back to RGB
/// space to preserve color accuracy.
///
/// Note: This function only works with discrete intensity levels and images
/// with 3 or more channels. Any floating-point image will be converted to
/// [Format.uint8] internally. If you need higher precision than 256 intensity
/// levels, convert your input image to a higher-precision format (e.g.
/// [Format.uint16] or [Format.uint32]) before calling this function.
///
/// The [maskChannel] of [mask] controls local strength from 0 to 1.
///
/// Processes each frame in place when possible. Keep the returned image
/// because palette, float and grayscale inputs can require conversion.
Image histogramStretch(Image src,
    {HistogramEqualizeMode mode = HistogramEqualizeMode.grayscale,
    num? outputRangeMin,
    num? outputRangeMax,
    double stretchClipRatio = 0.015,
    Image? mask,
    Channel maskChannel = Channel.luminance}) {
  if (src.hasPalette) {
    src = src.convert(
        format: src.palette!.format, numChannels: max(src.numChannels, 3));
  }
  // The algorithm only works with discrete intensity levels at the moment.
  if (src.formatType == FormatType.float) {
    src =
        src.convert(format: Format.uint8, numChannels: max(src.numChannels, 3));
  }
  // The result is always an RGB(A) image.
  if (src.numChannels < 3) {
    src = src.convert(numChannels: 3);
  }

  outputRangeMin = min(max(0, outputRangeMin ?? 0), src.maxChannelValue);
  outputRangeMax =
      min(max(0, outputRangeMax ?? src.maxChannelValue), src.maxChannelValue);

  // At most 65536 bins, so 32-bit images don't need billions of them.
  final maxBin = min(src.maxChannelValue.ceil(), 0xffff);
  final scale = maxBin / src.maxChannelValue;
  final minOutputBin = outputRangeMin * scale;
  final maxOutputBin = outputRangeMax * scale;

  for (final frame in src.frames) {
    // Take histogram
    final List<num> H =
        List<num>.generate(maxBin + 1, (_) => 0, growable: false);
    num validPixelCounts = 0;
    for (final p in frame) {
      if ((src.hasAlpha) && (p.a == 0)) {
        continue;
      }
      final l = mode == HistogramEqualizeMode.grayscale
          ? p.luminance
          : (_pixelToHsl(p)[2] * src.maxChannelValue);
      H[(l * scale).round().clamp(0, maxBin)]++;
      validPixelCounts++;
    }
    if (validPixelCounts == 0) continue;

    // Find the high & low percentile
    int lowPercentileBin = 0;
    int highPercentileBin = 0;
    num pCounter = 0;
    for (var l = 0; l < H.length; ++l) {
      pCounter += H[l];
      if (pCounter / validPixelCounts < stretchClipRatio) {
        lowPercentileBin++;
      }
      if (pCounter / validPixelCounts < 1 - stretchClipRatio) {
        highPercentileBin++;
      }
    }
    // Make sure highPercentileBin - lowPercentileBin >= 1
    highPercentileBin =
        min(maxBin, max(lowPercentileBin + 1, highPercentileBin));
    lowPercentileBin = max(0, min(lowPercentileBin, highPercentileBin - 1));

    final List<num> Hmap =
        List<num>.generate(maxBin + 1, (x) => x, growable: false);
    // works out a new mapping by re-scaling dynamic range
    final inputDynamicRange = highPercentileBin - lowPercentileBin;
    final outputDynamicRange = maxOutputBin - minOutputBin;
    for (var l = 0; l < H.length; ++l) {
      final newIntensityLv =
          (l - lowPercentileBin) * outputDynamicRange / inputDynamicRange +
              minOutputBin;
      Hmap[l] = max(minOutputBin, min(newIntensityLv.round(), maxOutputBin));
    }

    // produce output
    _applyHistogramTransform(frame, Hmap, mode, src.maxChannelValue, scale,
        mask: mask, maskChannel: maskChannel);
  }

  return src;
}

void _applyHistogramTransform(Image frame, List<num> Hmap,
    HistogramEqualizeMode mode, num maxChannelValue, num scale,
    {Image? mask, Channel maskChannel = Channel.luminance}) {
  for (final p in frame) {
    if ((frame.hasAlpha) && (p.a == 0)) {
      continue;
    }
    if (mode == HistogramEqualizeMode.grayscale) {
      final oriLuminance = p.luminance.clamp(0, maxChannelValue) * scale;
      final baseIndex = min(oriLuminance.floor(), Hmap.length - 1);
      final frac = oriLuminance - baseIndex;

      final newl = ((Hmap[baseIndex] * (1 - frac) +
                  Hmap[min(baseIndex + 1, Hmap.length - 1)] * frac) /
              scale)
          .round();

      final msk = mask?.getPixel(p.x, p.y).getChannelNormalized(maskChannel);
      if (msk == null) {
        p
          ..r = newl
          ..g = newl
          ..b = newl;
      } else {
        p
          ..r = mix(p.r, newl, msk)
          ..g = mix(p.g, newl, msk)
          ..b = mix(p.b, newl, msk);
      }
    } else {
      // color mode
      final hsl = _pixelToHsl(p);
      final oriLuminance = hsl[2].clamp(0, 1) * (Hmap.length - 1);
      final baseIndex = min(oriLuminance.floor(), Hmap.length - 1);
      final frac = oriLuminance - baseIndex;
      final newl = ((Hmap[baseIndex] * (1 - frac) +
                  Hmap[min(baseIndex + 1, Hmap.length - 1)] * frac) /
              scale)
          .round();

      final List<int> newRGB = [0, 0, 0];
      hslToRgb(hsl[0], hsl[1], newl / maxChannelValue, newRGB,
          maxValue: maxChannelValue);

      final msk = mask?.getPixel(p.x, p.y).getChannelNormalized(maskChannel);
      if (msk == null) {
        p
          ..r = newRGB[0]
          ..g = newRGB[1]
          ..b = newRGB[2];
      } else {
        p
          ..r = mix(p.r, newRGB[0], msk)
          ..g = mix(p.g, newRGB[1], msk)
          ..b = mix(p.b, newRGB[2], msk);
      }
    }
  }
}

// [rgbToHsl] expects channels in the range [0, 255], so the pixel is scaled
// through its normalized values to support any bit depth. HSL isn't defined for
// negative values, so they are treated as 0.
List<num> _pixelToHsl(Pixel p) => rgbToHsl(max(p.rNormalized, 0) * 255,
    max(p.gNormalized, 0) * 255, max(p.bNormalized, 0) * 255);
