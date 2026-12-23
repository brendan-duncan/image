import 'dart:math';

import '../color/color.dart';
import '../color/color_float16.dart';
import '../color/color_float32.dart';
import '../color/color_float64.dart';
import '../color/color_int16.dart';
import '../color/color_int32.dart';
import '../color/color_int8.dart';
import '../color/color_uint1.dart';
import '../color/color_uint16.dart';
import '../color/color_uint2.dart';
import '../color/color_uint32.dart';
import '../color/color_uint4.dart';
import '../color/color_uint8.dart';
import '../color/format.dart';

/// Returns the 8-bit red component of [c] (bits 0 through 7) packed by
/// [rgbaToUint32].
int uint32ToRed(int c) => c & 0xff;

/// Returns the 8-bit green component of [c] (bits 8 through 15) packed by
/// [rgbaToUint32].
int uint32ToGreen(int c) => (c >> 8) & 0xff;

/// Returns the 8-bit blue component of [c] (bits 16 through 23) packed by
/// [rgbaToUint32].
int uint32ToBlue(int c) => (c >> 16) & 0xff;

/// Returns the 8-bit alpha component of [c] (bits 24 through 31) packed by
/// [rgbaToUint32].
int uint32ToAlpha(int c) => (c >> 24) & 0xff;

/// Packs [r], [g], [b] and [a] as `0xAABBGGRR`, clamping each to 0 through
/// 255. Red occupies the least significant byte.
///
/// ```dart
/// final red = img.rgbaToUint32(255, 0, 0, 255);
/// ```
int rgbaToUint32(int r, int g, int b, int a) =>
    r.clamp(0, 255) |
    (g.clamp(0, 255) << 8) |
    (b.clamp(0, 255) << 16) |
    (a.clamp(0, 255) << 24);

const _floatFormats = {Format.float16, Format.float32, Format.float64};

Color _convertColor(Color c, Color c2, num a) {
  final numChannels = c2.length;
  final format = c2.format;
  final fromFormat = c.palette?.format ?? c.format;
  final cl = c.length;
  if (numChannels == 1) {
    var g = c.length > 2 ? c.luminance : c[0];
    if (!_floatFormats.contains(fromFormat)) {
      // convertFormatValue casts the value of an integer format to int.
      g = g.floor();
    }
    c2[0] = convertFormatValue(g, fromFormat, format);
  } else if (numChannels == 2) {
    // A 2 channel image is grayscale+alpha, so a wider color contributes its
    // luminance and its alpha, not its first two channels.
    var g = cl > 2 ? c.luminance : c[0];
    if (!_floatFormats.contains(fromFormat)) {
      // convertFormatValue casts the value of an integer format to int.
      g = g.floor();
    }
    c2[0] = convertFormatValue(g, fromFormat, format);
    c2[1] = convertFormatValue(cl == 2 ? c[1] : c.a, fromFormat, format);
  } else if (numChannels <= cl) {
    for (var ci = 0; ci < numChannels; ++ci) {
      c2[ci] = convertFormatValue(c[ci], fromFormat, format);
    }
  } else {
    if (cl == 2) {
      final l = convertFormatValue(c[0], fromFormat, format);
      if (numChannels == 3) {
        c2[0] = l;
        c2[1] = l;
        c2[2] = l;
      } else {
        final a = convertFormatValue(c[1], fromFormat, format);
        c2[0] = l;
        c2[1] = l;
        c2[2] = l;
        c2[3] = a;
      }
    } else {
      for (var ci = 0; ci < cl; ++ci) {
        c2[ci] = convertFormatValue(c[ci], fromFormat, format);
      }
      final v = cl == 1 ? c2[0] : 0;
      for (var ci = cl; ci < numChannels; ++ci) {
        c2[ci] = ci == 3 ? a : v;
      }
    }
  }
  return c2;
}

/// Converts [c] to [format] and [numChannels], defaulting to the source
/// layout. A one-channel output uses luminance. When expanding RGB to RGBA,
/// [alpha] is in destination units and defaults to zero (transparent).
///
/// Returns a new color unless [to] is supplied. In that case its layout takes
/// precedence and the same object is updated and returned.
Color convertColor(Color c,
    {Color? to, Format? format, int? numChannels, num? alpha}) {
  final fromFormat = c.palette?.format ?? c.format;
  format = to?.format ?? format ?? c.format;
  numChannels = to?.length ?? numChannels ?? c.length;
  alpha ??= 0;

  // A gray and alpha palette color can't be copied with set, since its a is
  // always opaque.
  final isGrayAlphaPalette = c.palette != null && c.length == 2;

  if (format == fromFormat && numChannels == c.length && !isGrayAlphaPalette) {
    if (to == null) {
      return c.clone();
    }
    to.set(c);
    return to;
  }

  switch (format) {
    case Format.uint8:
      final c2 = to ?? ColorUint8(numChannels);
      return _convertColor(c, c2, alpha);
    case Format.uint1:
      final c2 = to ?? ColorUint1(numChannels);
      return _convertColor(c, c2, alpha);
    case Format.uint2:
      final c2 = to ?? ColorUint2(numChannels);
      return _convertColor(c, c2, alpha);
    case Format.uint4:
      final c2 = to ?? ColorUint4(numChannels);
      return _convertColor(c, c2, alpha);
    case Format.uint16:
      final c2 = to ?? ColorUint16(numChannels);
      return _convertColor(c, c2, alpha);
    case Format.uint32:
      final c2 = to ?? ColorUint32(numChannels);
      return _convertColor(c, c2, alpha);
    case Format.int8:
      final c2 = to ?? ColorInt8(numChannels);
      return _convertColor(c, c2, alpha);
    case Format.int16:
      final c2 = to ?? ColorInt16(numChannels);
      return _convertColor(c, c2, alpha);
    case Format.int32:
      final c2 = to ?? ColorInt32(numChannels);
      return _convertColor(c, c2, alpha);
    case Format.float16:
      final c2 = to ?? ColorFloat16(numChannels);
      return _convertColor(c, c2, alpha);
    case Format.float32:
      final c2 = to ?? ColorFloat32(numChannels);
      return _convertColor(c, c2, alpha);
    case Format.float64:
      final c2 = to ?? ColorFloat64(numChannels);
      return _convertColor(c, c2, alpha);
  }
}

/// Returns the luminance (grayscale) value of the color. A color with 1 or 2
/// channels is already grayscale, so this is its first channel.
num getLuminance(Color c) =>
    c.length < 3 ? c.r : 0.299 * c.r + 0.587 * c.g + 0.114 * c.b;

/// Returns the normalized \[0, 1\] luminance (grayscale) value of the color.
/// A color with 1 or 2 channels is already grayscale, so this is its first
/// channel.
num getLuminanceNormalized(Color c) => c.length < 3
    ? c.rNormalized
    : 0.299 * c.rNormalized + 0.587 * c.gNormalized + 0.114 * c.bNormalized;

/// Returns the luminance (grayscale) value of the color.
num getLuminanceRgb(num r, num g, num b) => 0.299 * r + 0.587 * g + 0.114 * b;

/// Converts a normalized sRGB color channel value to linear light, using the
/// sRGB transfer function. 0.5 becomes about 0.214: the stored value halfway
/// up is only about a fifth of the light. Values outside \[0, 1\] are
/// extended, mirrored for negative values.
double srgbToLinear(num c) {
  final v = c.abs();
  final l = v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();
  return c < 0 ? -l : l;
}

/// Converts a normalized linear light color channel value to sRGB, the
/// inverse of [srgbToLinear].
double linearToSrgb(num c) {
  final v = c.abs();
  final s =
      v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4).toDouble() - 0.055;
  return c < 0 ? -s : s;
}

/// Writes three RGB integers into [rgb], scaled to [maxValue]. Supply [hue] in
/// turns (one turn is 360 degrees), [saturation] and [lightness] from 0 to 1.
/// Provide at least three writable entries.
void hslToRgb(num hue, num saturation, num lightness, List<int> rgb,
    {num maxValue = 255}) {
  if (saturation == 0) {
    final gray = (lightness * maxValue).toInt();
    rgb[0] = gray;
    rgb[1] = gray;
    rgb[2] = gray;
    return;
  }

  num hue2rgb(num p, num q, num t) {
    if (t < 0.0) {
      t += 1.0;
    }
    if (t > 1) {
      t -= 1.0;
    }
    if (t < 1.0 / 6.0) {
      return p + (q - p) * 6.0 * t;
    }
    if (t < 1.0 / 2.0) {
      return q;
    }
    if (t < 2.0 / 3.0) {
      return p + (q - p) * (2.0 / 3.0 - t) * 6.0;
    }
    return p;
  }

  final q = lightness < 0.5
      ? lightness * (1.0 + saturation)
      : lightness + saturation - lightness * saturation;
  final p = 2.0 * lightness - q;

  final r = hue2rgb(p, q, hue + 1.0 / 3.0);
  final g = hue2rgb(p, q, hue);
  final b = hue2rgb(p, q, hue - 1.0 / 3.0);

  rgb[0] = (r * maxValue).round();
  rgb[1] = (g * maxValue).round();
  rgb[2] = (b * maxValue).round();
}

/// Writes hue in degrees, saturation from 0 to 1 and value into the first
/// three entries of [hsv]. Value uses the input scale. Supply [r], [g] and [b]
/// from 0 to 1 for use with [hsvToRgb].
void rgbToHsv(num r, num g, num b, List<num> hsv) {
  final minCh = min(r, min(g, b));
  final maxCh = max(r, max(g, b));
  final delta = maxCh - minCh;

  if (maxCh == 0 || delta == 0) {
    hsv[0] = 0;
    hsv[1] = 0;
    hsv[2] = maxCh;
    return;
  }

  num h, s, v;
  v = maxCh;
  s = delta / maxCh; // s

  if (r == maxCh) {
    h = (g - b) / delta; // between yellow & magenta
  } else if (g == maxCh) {
    h = 2 + (b - r) / delta; // between cyan & yellow
  } else {
    h = 4 + (r - g) / delta; // between magenta & cyan
  }
  h *= 60; // degrees
  if (h < 0) {
    h += 360;
  }
  hsv[0] = h;
  hsv[1] = s;
  hsv[2] = v;
}

/// Writes normalized RGB into the first three entries of [rgb]. [h] is hue in
/// degrees and wraps at 360. [s] and [v] are saturation and value from 0 to 1.
void hsvToRgb(num h, num s, num v, List<num> rgb) {
  if (s == 0) {
    final g = v.clamp(0, 1);
    rgb[0] = g;
    rgb[1] = g;
    rgb[2] = g;
    return;
  }

  // Wrap the hue into [0, 360). A non-finite hue has no meaningful angle, so
  // treat it as 0. A tiny negative hue can round up to exactly 360.
  if (!h.isFinite) {
    h = 0;
  }
  h %= 360;
  if (h >= 360) {
    h = 0;
  }

  h /= 60.0;
  final i = h.floor();
  final f = h - i;
  final p = (v * (1 - s)).clamp(0, 1);
  final q = (v * (1 - s * f)).clamp(0, 1);
  final t = (v * (1 - s * (1 - f))).clamp(0, 1);

  switch (i) {
    case 0:
      rgb[0] = v;
      rgb[1] = t;
      rgb[2] = p;
      return;
    case 1:
      rgb[0] = q;
      rgb[1] = v;
      rgb[2] = p;
      return;
    case 2:
      rgb[0] = p;
      rgb[1] = v;
      rgb[2] = t;
      return;
    case 3:
      rgb[0] = p;
      rgb[1] = q;
      rgb[2] = v;
      return;
    case 4:
      rgb[0] = t;
      rgb[1] = p;
      rgb[2] = v;
      return;
    default: // case 5
      rgb[0] = v;
      rgb[1] = p;
      rgb[2] = q;
      return;
  }
}

/// Convert an RGB color to HSL, where r, g and b are in the range \[0, 255\].
/// Returns a list \[h, s, l\] with values in the range \[0, 1\].
List<num> rgbToHsl(num r, num g, num b) {
  r /= 255.0;
  g /= 255.0;
  b /= 255.0;
  final mx = max(r, max(g, b));
  final mn = min(r, min(g, b));
  num h;
  final l = (mx + mn) / 2.0;

  if (mx == mn) {
    return [0.0, 0.0, l];
  }

  final d = mx - mn;

  final s = l > 0.5 ? d / (2.0 - mx - mn) : d / (mx + mn);

  if (mx == r) {
    h = (g - b) / d + (g < b ? 6.0 : 0.0);
  } else if (mx == g) {
    h = (b - r) / d + 2.0;
  } else {
    h = (r - g) / d + 4.0;
  }

  h /= 6.0;

  return [h, s, l];
}

/// Returns CIE XYZ coordinates for Lab lightness [l] and color axes [a] and
/// [b]. Uses D65 reference white with Y at 100 and truncates to integers.
List<int> labToXyz(num l, num a, num b) {
  num y = (l + 16.0) / 116.0;
  num x = y + (a / 500.0);
  num z = y - (b / 200.0);
  if (pow(x, 3) > 0.008856) {
    x = pow(x, 3);
  } else {
    x = (x - 16.0 / 116) / 7.787;
  }
  if (pow(y, 3) > 0.008856) {
    y = pow(y, 3);
  } else {
    y = (y - 16.0 / 116.0) / 7.787;
  }
  if (pow(z, 3) > 0.008856) {
    z = pow(z, 3);
  } else {
    z = (z - 16.0 / 116.0) / 7.787;
  }

  return [(x * 95.047).toInt(), (y * 100.0).toInt(), (z * 108.883).toInt()];
}

/// Converts CIE XYZ with reference white Y at 100 into a new list of red,
/// green and blue sRGB values rounded and clamped to 0 through 255.
List<int> xyzToRgb(num x, num y, num z) {
  x /= 100;
  y /= 100;
  z /= 100;
  num r = (3.240454836 * x) + (-1.537138850 * y) + (-0.498531547 * z);
  num g = (-0.96926639 * x) + (1.87601093 * y) + (0.041556082 * z);
  num b = (0.05564342 * x) + (-0.20402585 * y) + (1.05722516 * z);
  if (r > 0.0031308) {
    r = (1.055 * pow(r, 0.4166666667)) - 0.055;
  } else {
    r *= 12.92;
  }
  if (g > 0.0031308) {
    g = (1.055 * pow(g, 0.4166666667)) - 0.055;
  } else {
    g *= 12.92;
  }
  if (b > 0.0031308) {
    b = (1.055 * pow(b, 0.4166666667)) - 0.055;
  } else {
    b *= 12.92;
  }

  return [
    (r * 255).clamp(0, 255).round(),
    (g * 255).clamp(0, 255).round(),
    (b * 255).clamp(0, 255).round()
  ];
}

/// Converts cyan [c], magenta [m], yellow [y] and black [k] from 0 to 255.
/// Writes the 8-bit RGB result into the first three entries of [rgb].
void cmykToRgb(num c, num m, num y, num k, List<int> rgb) {
  c /= 255.0;
  m /= 255.0;
  y /= 255.0;
  k /= 255.0;
  rgb[0] = (255.0 * (1.0 - c) * (1.0 - k)).round();
  rgb[1] = (255.0 * (1.0 - m) * (1.0 - k)).round();
  rgb[2] = (255.0 * (1.0 - y) * (1.0 - k)).round();
}

/// Converts CIE Lab coordinates [l], [a] and [b] to an RGB list using D65
/// reference white and an 8-bit output scale.
List<int> labToRgb(num l, num a, num b) {
  const refX = 95.047;
  const refY = 100.000;
  const refZ = 108.883;

  num y = (l + 16.0) / 116.0;
  num x = a / 500.0 + y;
  num z = y - b / 200.0;

  final y3 = pow(y, 3);
  if (y3 > 0.008856) {
    y = y3;
  } else {
    y = (y - 16 / 116) / 7.787;
  }

  final x3 = pow(x, 3);
  if (x3 > 0.008856) {
    x = x3;
  } else {
    x = (x - 16 / 116) / 7.787;
  }

  final z3 = pow(z, 3);
  if (z3 > 0.008856) {
    z = z3;
  } else {
    z = (z - 16 / 116) / 7.787;
  }

  x *= refX;
  y *= refY;
  z *= refZ;

  x /= 100.0;
  y /= 100.0;
  z /= 100.0;

  // xyz to rgb
  num R = x * 3.240454836 + y * (-1.537138850) + z * (-0.498531547);
  num G = x * (-0.96926639) + y * 1.87601093 + z * 0.041556082;
  num B = x * 0.05564342 + y * (-0.20402585) + z * 1.05722516;

  if (R > 0.0031308) {
    R = 1.055 * (pow(R, 1.0 / 2.4)) - 0.055;
  } else {
    R = 12.92 * R;
  }

  if (G > 0.0031308) {
    G = 1.055 * (pow(G, 1.0 / 2.4)) - 0.055;
  } else {
    G = 12.92 * G;
  }

  if (B > 0.0031308) {
    B = 1.055 * (pow(B, 1.0 / 2.4)) - 0.055;
  } else {
    B = 12.92 * B;
  }

  return [
    (R * 255.0).clamp(0, 255).round(),
    (G * 255.0).clamp(0, 255).round(),
    (B * 255.0).clamp(0, 255).round()
  ];
}

/// Returns CIE XYZ coordinates for 8-bit sRGB inputs [r], [g] and [b]. The D65
/// reference white has Y equal to 100.
List<num> rgbToXyz(num r, num g, num b) {
  r = r / 255.0;
  g = g / 255.0;
  b = b / 255.0;

  if (r > 0.04045) {
    r = pow((r + 0.055) / 1.055, 2.4);
  } else {
    r = r / 12.92;
  }
  if (g > 0.04045) {
    g = pow((g + 0.055) / 1.055, 2.4);
  } else {
    g = g / 12.92;
  }
  if (b > 0.04045) {
    b = pow((b + 0.055) / 1.055, 2.4);
  } else {
    b = b / 12.92;
  }

  r = r * 100.0;
  g = g * 100.0;
  b = b * 100.0;

  return [
    r * 0.4124564 + g * 0.3575761 + b * 0.1804375,
    r * 0.2126729 + g * 0.7151522 + b * 0.0721750,
    r * 0.0193339 + g * 0.1191920 + b * 0.9503041
  ];
}

/// Returns Lab lightness and the two color axes for CIE XYZ coordinates
/// relative to D65 white (95.047, 100, 108.883).
List<num> xyzToLab(num x, num y, num z) {
  x = x / 95.047;
  y = y / 100.0;
  z = z / 108.883;

  if (x > 0.008856) {
    x = pow(x, 1 / 3.0);
  } else {
    x = (7.787 * x) + (16 / 116.0);
  }
  if (y > 0.008856) {
    y = pow(y, 1 / 3.0);
  } else {
    y = (7.787 * y) + (16 / 116.0);
  }
  if (z > 0.008856) {
    z = pow(z, 1 / 3.0);
  } else {
    z = (7.787 * z) + (16 / 116.0);
  }

  return [(116.0 * y) - 16, 500.0 * (x - y), 200.0 * (y - z)];
}

/// Converts 8-bit sRGB inputs [r], [g] and [b] to a list of CIE Lab
/// coordinates using D65 reference white.
List<num> rgbToLab(num r, num g, num b) {
  r = r / 255.0;
  g = g / 255.0;
  b = b / 255.0;

  if (r > 0.04045) {
    r = pow((r + 0.055) / 1.055, 2.4);
  } else {
    r = r / 12.92;
  }
  if (g > 0.04045) {
    g = pow((g + 0.055) / 1.055, 2.4);
  } else {
    g = g / 12.92;
  }
  if (b > 0.04045) {
    b = pow((b + 0.055) / 1.055, 2.4);
  } else {
    b = b / 12.92;
  }

  r = r * 100.0;
  g = g * 100.0;
  b = b * 100.0;

  num x = r * 0.4124564 + g * 0.3575761 + b * 0.1804375;
  num y = r * 0.2126729 + g * 0.7151522 + b * 0.0721750;
  num z = r * 0.0193339 + g * 0.1191920 + b * 0.9503041;

  x = x / 95.047;
  y = y / 100.0;
  z = z / 108.883;

  if (x > 0.008856) {
    x = pow(x, 1 / 3.0);
  } else {
    x = (7.787 * x) + (16 / 116.0);
  }
  if (y > 0.008856) {
    y = pow(y, 1 / 3.0);
  } else {
    y = (7.787 * y) + (16 / 116.0);
  }
  if (z > 0.008856) {
    z = pow(z, 1 / 3.0);
  } else {
    z = (7.787 * z) + (16 / 116.0);
  }

  return [(116.0 * y) - 16, 500.0 * (x - y), 200.0 * (y - z)];
}
