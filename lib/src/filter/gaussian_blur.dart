import 'dart:math';

import '../color/channel.dart';
import '../image/image.dart';
import 'separable_convolution.dart';
import 'separable_kernel.dart';

Map<int, SeparableKernel> _gaussianKernelCache = {};

/// Apply Gaussian blur to the [src] image. [radius] determines how many pixels
/// away from the current pixel should contribute to the blur, where 0 is no
/// blur and the larger the radius, the stronger the blur.
///
/// If [linearBlend] is true, the colors, taken as sRGB, are averaged as linear
/// light, which is slower but keeps bright details from fading into darker
/// surroundings.
///
/// Blurs alpha as well as color. A nonpositive radius leaves the input
/// unchanged.
///
/// The [maskChannel] of [mask] blends each pass with the original pixels.
///
/// Updates all frames in place and returns the result. Palette inputs may
/// return a converted image.
///
/// ```dart
/// final result = img.gaussianBlur(image, radius: 3);
/// ```
Image gaussianBlur(Image src,
    {required int radius,
    bool linearBlend = false,
    Image? mask,
    Channel maskChannel = Channel.luminance}) {
  if (radius <= 0) {
    return src;
  }

  SeparableKernel kernel;

  if (_gaussianKernelCache.containsKey(radius)) {
    kernel = _gaussianKernelCache[radius]!;
  } else {
    // Compute coefficients
    final num sigma = radius * (2.0 / 3.0);
    final num s = 2.0 * sigma * sigma;

    kernel = SeparableKernel(radius);

    num sum = 0.0;
    for (var x = -radius; x <= radius; ++x) {
      final num c = exp(-(x * x) / s);
      sum += c;
      kernel[x + radius] = c;
    }
    // Normalize the coefficients
    kernel.scaleCoefficients(1.0 / sum);

    // Cache the kernel for this radius so we don't have to recompute it
    // next time.
    _gaussianKernelCache[radius] = kernel;
  }

  return separableConvolution(src,
      kernel: kernel,
      linearBlend: linearBlend,
      mask: mask,
      maskChannel: maskChannel);
}
