import 'dart:math';
import 'dart:typed_data';

import '../color/format.dart';
import '../image/image.dart';
import '../image/image_data_float32.dart';
import '../image/image_data_uint16.dart';
import '../image/image_data_uint8.dart';
import '../image/interpolation.dart';
import '../image/pixel.dart';
import '_resize_bytes.dart';

// Resizing with a filter that widens as the image shrinks, so every source
// pixel contributes to the result. Interpolating between the pixels around a
// single point skips most of them instead. The filters and their placement are
// the same as Pillow's.
//
// The rows are filtered horizontally as they're read, and only the ones the
// current output row needs are kept. An output row is written after every
// source row up to it has been read, so an image can shrink in place.

/// Whether resizing with [dx] and [dy] source pixels for each destination pixel
/// uses [resizeFiltered].
bool usesFilteredResize(Interpolation interpolation, double dx, double dy) {
  switch (interpolation) {
    case Interpolation.lanczos:
      return true;
    case Interpolation.linear:
    case Interpolation.cubic:
      return dx > 1 || dy > 1;
    case Interpolation.nearest:
    case Interpolation.average:
      return false;
  }
}

/// Whether [resizeFilteredInPlace] supports [frame].
bool canResizeFilteredInPlace(Image frame) {
  final data = frame.data;
  return !frame.hasPalette &&
      (data is ImageDataUint8 ||
          data is ImageDataUint16 ||
          data is ImageDataFloat32);
}

/// Shrinks [frame] to [width] x [height], neither larger than it is now,
/// reusing its storage.
void resizeFilteredInPlace(
    Image frame, int width, int height, Interpolation interpolation) {
  _resize(_Source(frame, 1), _Target(frame, width), interpolation, 0, 0, width,
      height, 0, 0, frame.width / width, frame.height / height);
  frame.data!.width = width;
  frame.data!.height = height;
}

/// Resizes [frame], with its EXIF [orientation] applied, to the [w] x [h]
/// region at ([x1], [y1]) of [dst], which has the same format and channels.
/// The region covers the source from ([srcX], [srcY]), with [dx] and [dy]
/// source pixels for each destination pixel.
///
/// Neither image can have a palette. Only uint8 images support an
/// [orientation] other than 1.
void resizeFiltered(Image frame, Image dst, Interpolation interpolation, int x1,
    int y1, int w, int h, double dx, double dy,
    {double srcX = 0, double srcY = 0, int orientation = 1}) {
  _resize(_Source(frame, orientation), _Target(dst, dst.width), interpolation,
      x1, y1, w, h, srcX, srcY, dx, dy);
}

double _triangle(double x) {
  final a = x.abs();
  return a < 1 ? 1 - a : 0;
}

// Catmull-Rom, as Image.getPixelCubic.
double _catmullRom(double x) {
  final a = x.abs();
  return a < 1
      ? (1.5 * a - 2.5) * a * a + 1
      : a < 2
          ? ((-0.5 * a + 2.5) * a - 4) * a + 2
          : 0;
}

double _sinc(double x) => x == 0 ? 1 : sin(pi * x) / (pi * x);

double _lanczos3(double x) => x.abs() < 3 ? _sinc(x) * _sinc(x / 3) : 0;

// The source pixels that contribute to each destination pixel along an axis,
// and their weights, which add up to 1.
class _Weights {
  final Int32List first;
  final Int32List count;

  /// The weights of destination pixel i start at i * [stride].
  final Float64List values;
  final int stride;

  /// [values] times [intScale], for filtering bytes with integers.
  late final Int32List intValues =
      Int32List.fromList([for (final v in values) (v * intScale).round()]);

  static const intScale = 1 << 29;

  _Weights._(this.first, this.count, this.values, this.stride);

  factory _Weights(Interpolation interpolation, int srcSize, int size,
      double offset, double step) {
    final (filter, radius) = switch (interpolation) {
      Interpolation.cubic => (_catmullRom, 2.0),
      Interpolation.lanczos => (_lanczos3, 3.0),
      _ => (_triangle, 1.0),
    };
    final scale = max(1.0, step);
    final support = radius * scale;
    final stride = min(srcSize, support.ceil() * 2 + 1);
    final first = Int32List(size);
    final count = Int32List(size);
    final values = Float64List(size * stride);
    for (var i = 0; i < size; ++i) {
      final center = offset + (i + 0.5) * step;
      final start = (center - support + 0.5).toInt().clamp(0, srcSize - 1);
      final end = (center + support + 0.5).toInt().clamp(start + 1, srcSize);
      final n = min(end - start, stride);
      var sum = 0.0;
      for (var k = 0; k < n; ++k) {
        final v = filter((start + k + 0.5 - center) / scale);
        values[i * stride + k] = v;
        sum += v;
      }
      for (var k = 0; k < n; ++k) {
        values[i * stride + k] /= sum;
      }
      first[i] = start;
      count[i] = n;
    }
    return _Weights._(first, count, values, stride);
  }
}

// Reads the rows of an image as doubles.
class _Source {
  final Image image;
  final int width;
  final int height;
  final int channels;
  final OrientedSource? _bytes;
  Pixel? _pixel;

  _Source(this.image, int orientation)
      : width = orientedWidth(image, orientation),
        height = orientedHeight(image, orientation),
        channels = image.numChannels,
        _bytes = image.format == Format.uint8
            ? OrientedSource(image, orientation)
            : null {
    assert(orientation == 1 || _bytes != null);
  }

  /// Reads pixels [x0] to [x1] of row [y] to the same positions of [out].
  void read(int y, int x0, int x1, Float64List out) {
    final nc = channels;
    final start = x0 * nc;
    final end = x1 * nc;
    final bytes = _bytes;
    final data = image.data;
    if (bytes != null) {
      final src = bytes.bytes;
      final step = bytes.colStep;
      var si = bytes.row(y) + x0 * step;
      if (step == nc) {
        for (var i = start; i < end; ++i) {
          out[i] = src[si++].toDouble();
        }
      } else {
        for (var i = start; i < end; si += step) {
          for (var c = 0; c < nc; ++c) {
            out[i++] = src[si + c].toDouble();
          }
        }
      }
    } else if (data is ImageDataUint16 && !image.hasPalette) {
      final src = data.data;
      final row = y * width * nc;
      for (var i = start; i < end; ++i) {
        out[i] = src[row + i].toDouble();
      }
    } else if (data is ImageDataFloat32) {
      final src = data.data;
      final row = y * width * nc;
      for (var i = start; i < end; ++i) {
        out[i] = src[row + i];
      }
    } else {
      for (var x = x0, i = start; x < x1; ++x) {
        final p = _pixel = image.getPixel(x, y, _pixel);
        for (var c = 0; c < nc; ++c) {
          out[i++] = p[c].toDouble();
        }
      }
    }
  }

  /// Whether pixels have different alpha, none of it negative, as signed and
  /// float formats allow. Colors are only weighted by alpha if so.
  bool hasMixedAlpha() {
    final nc = channels;
    if (nc.isOdd) {
      return false;
    }
    final bytes = _bytes?.bytes;
    if (bytes != null) {
      final first = bytes[nc - 1];
      for (var i = nc - 1, n = width * height * nc; i < n; i += nc) {
        if (bytes[i] != first) {
          return true;
        }
      }
      return false;
    }
    num? first;
    var isMixed = false;
    for (final p in image) {
      final a = p.a;
      first ??= a;
      isMixed = isMixed || a != first;
      if (a < 0) {
        return false;
      }
    }
    return isMixed;
  }
}

// Writes the rows of an image, seen as [width] pixels wide.
class _Target {
  final Image image;
  final int width;
  final double _low;
  final double _high;
  Pixel? _pixel;

  _Target(this.image, this.width)
      : _low = image.formatType == FormatType.int
            ? -image.maxChannelValue - 1.0
            : 0,
        _high = image.maxChannelValue.toDouble();

  int _round(double v) => (v <= _low
          ? _low
          : v >= _high
              ? _high
              : v)
      .round();

  /// Writes the [w] pixels of [row] to ([x], [y]).
  void write(int x, int y, int w, Float64List row) {
    final nc = image.numChannels;
    final n = w * nc;
    final data = image.data;
    var di = (y * width + x) * nc;
    if (data is ImageDataUint8) {
      final out = data.data;
      for (var i = 0; i < n; ++i) {
        final v = row[i];
        out[di++] = v <= 0
            ? 0
            : v >= 255
                ? 255
                : (v + 0.5).toInt();
      }
    } else if (data is ImageDataUint16) {
      final out = data.data;
      for (var i = 0; i < n; ++i) {
        final v = row[i];
        out[di++] = v <= 0
            ? 0
            : v >= 65535
                ? 65535
                : (v + 0.5).toInt();
      }
    } else if (data is ImageDataFloat32) {
      final out = data.data;
      for (var i = 0; i < n; ++i) {
        out[di++] = row[i];
      }
    } else {
      final isFloat = image.formatType == FormatType.float;
      for (var i = 0, px = x; i < n; ++px) {
        final p = _pixel = image.getPixel(px, y, _pixel);
        for (var c = 0; c < nc; ++c, ++i) {
          p[c] = isFloat ? row[i] : _round(row[i]);
        }
      }
    }
  }
}

void _resize(_Source src, _Target dst, Interpolation interpolation, int x1,
    int y1, int w, int h, double srcX, double srcY, double dx, double dy) {
  if (w <= 0 || h <= 0) {
    return;
  }
  final nc = src.channels;
  final columns = _Weights(interpolation, src.width, w, srcX, dx);
  final rows = _Weights(interpolation, src.height, h, srcY, dy);
  final x0 = columns.first[0];
  final xEnd = columns.first[w - 1] + columns.count[w - 1];

  final isMixed = src.hasMixedAlpha();
  // The filters with negative weights can overshoot.
  final hasRange = isMixed && interpolation != Interpolation.linear;
  final colors = nc - 1;
  // Images with mixed alpha also have the colors weighted by alpha, and the
  // range of the visible colors.
  final sums = isMixed ? nc + colors : nc;
  final planes = hasRange ? sums + 2 * colors : sums;

  final line = Float64List(src.width * nc);
  final kept = List.generate(rows.stride, (_) => Float64List(w * planes));
  final sum = Float64List(w * planes);
  final out = isMixed ? Float64List(w * nc) : sum;

  final bytes = src._bytes;
  var next = rows.first[0];
  for (var y = 0; y < h; ++y) {
    final first = rows.first[y];
    final count = rows.count[y];
    for (; next < first + count; ++next) {
      // A row this far above the others isn't used.
      if (next < first) {
        continue;
      }
      final row = kept[next % rows.stride];
      if (bytes != null && !isMixed) {
        _filterByteRow(
            bytes.bytes, bytes.row(next), bytes.colStep, columns, w, nc, row);
        continue;
      }
      src.read(next, x0, xEnd, line);
      if (isMixed) {
        _filterMixedRow(line, columns, w, nc, planes, hasRange, row);
      } else {
        _filterRow(line, columns, w, nc, row);
      }
    }

    sum.fillRange(0, sum.length, 0);
    if (hasRange) {
      for (var i = sums; i < sum.length; i += planes) {
        for (var c = 0; c < colors; ++c) {
          sum[i + c] = double.infinity;
          sum[i + colors + c] = double.negativeInfinity;
        }
      }
    }
    for (var k = 0; k < count; ++k) {
      final weight = rows.values[y * rows.stride + k];
      final row = kept[(first + k) % rows.stride];
      if (hasRange) {
        _addRangeRow(row, weight, sums, colors, planes, sum);
      } else {
        _addRow(row, weight, sum);
      }
    }
    if (isMixed) {
      _divideByAlpha(sum, w, nc, sums, planes, hasRange, out);
    }
    dst.write(x1, y1 + y, w, out);
  }
}

// These are kept as separate small functions, which the compiler optimizes
// much better than one large one.

void _filterRow(
    Float64List line, _Weights columns, int w, int nc, Float64List out) {
  final values = columns.values;
  final stride = columns.stride;
  if (nc == 3) {
    for (var x = 0, di = 0; x < w; ++x, di += 3) {
      var si = columns.first[x] * 3;
      var r = 0.0;
      var g = 0.0;
      var b = 0.0;
      for (var k = x * stride, e = k + columns.count[x]; k < e; ++k, si += 3) {
        final v = values[k];
        r += line[si] * v;
        g += line[si + 1] * v;
        b += line[si + 2] * v;
      }
      out[di] = r;
      out[di + 1] = g;
      out[di + 2] = b;
    }
  } else if (nc == 4) {
    for (var x = 0, di = 0; x < w; ++x, di += 4) {
      var si = columns.first[x] * 4;
      var r = 0.0;
      var g = 0.0;
      var b = 0.0;
      var a = 0.0;
      for (var k = x * stride, e = k + columns.count[x]; k < e; ++k, si += 4) {
        final v = values[k];
        r += line[si] * v;
        g += line[si + 1] * v;
        b += line[si + 2] * v;
        a += line[si + 3] * v;
      }
      out[di] = r;
      out[di + 1] = g;
      out[di + 2] = b;
      out[di + 3] = a;
    }
  } else {
    for (var x = 0, di = 0; x < w; ++x) {
      final start = columns.first[x] * nc;
      for (var c = 0; c < nc; ++c) {
        var sum = 0.0;
        var si = start + c;
        for (var k = x * stride, e = k + columns.count[x];
            k < e;
            ++k, si += nc) {
          sum += line[si] * values[k];
        }
        out[di++] = sum;
      }
    }
  }
}

// As _filterRow for a row of bytes starting at [base], with [step] bytes from
// one pixel to the next. Integers are up to twice as fast as converting each
// byte to double.
void _filterByteRow(Uint8List src, int base, int step, _Weights columns, int w,
    int nc, Float64List out) {
  final values = columns.intValues;
  final stride = columns.stride;
  const scale = 1 / _Weights.intScale;
  if (nc == 3) {
    for (var x = 0, di = 0; x < w; ++x, di += 3) {
      var si = base + columns.first[x] * step;
      var r = 0;
      var g = 0;
      var b = 0;
      for (var k = x * stride, e = k + columns.count[x];
          k < e;
          ++k, si += step) {
        final v = values[k];
        r += src[si] * v;
        g += src[si + 1] * v;
        b += src[si + 2] * v;
      }
      out[di] = r * scale;
      out[di + 1] = g * scale;
      out[di + 2] = b * scale;
    }
  } else if (nc == 4) {
    for (var x = 0, di = 0; x < w; ++x, di += 4) {
      var si = base + columns.first[x] * step;
      var r = 0;
      var g = 0;
      var b = 0;
      var a = 0;
      for (var k = x * stride, e = k + columns.count[x];
          k < e;
          ++k, si += step) {
        final v = values[k];
        r += src[si] * v;
        g += src[si + 1] * v;
        b += src[si + 2] * v;
        a += src[si + 3] * v;
      }
      out[di] = r * scale;
      out[di + 1] = g * scale;
      out[di + 2] = b * scale;
      out[di + 3] = a * scale;
    }
  } else {
    for (var x = 0, di = 0; x < w; ++x) {
      final start = base + columns.first[x] * step;
      for (var c = 0; c < nc; ++c) {
        var sum = 0;
        var si = start + c;
        for (var k = x * stride, e = k + columns.count[x];
            k < e;
            ++k, si += step) {
          sum += src[si] * values[k];
        }
        out[di++] = sum * scale;
      }
    }
  }
}

// As _filterRow, also summing each color weighted by alpha, since the color of
// transparent pixels shouldn't bleed into visible ones, and finding the lowest
// and highest visible colors.
void _filterMixedRow(Float64List line, _Weights columns, int w, int nc,
    int planes, bool hasRange, Float64List out) {
  final values = columns.values;
  final colors = nc - 1;
  for (var x = 0, di = 0; x < w; ++x, di += planes) {
    final start = columns.first[x] * nc;
    final k0 = x * columns.stride;
    final n = columns.count[x];
    var alpha = 0.0;
    for (var k = 0, si = start + colors; k < n; ++k, si += nc) {
      alpha += line[si] * values[k0 + k];
    }
    out[di + colors] = alpha;

    for (var c = 0; c < colors; ++c) {
      var plain = 0.0;
      var weighted = 0.0;
      for (var k = 0, si = start; k < n; ++k, si += nc) {
        final v = line[si + c] * values[k0 + k];
        plain += v;
        weighted += v * line[si + colors];
      }
      out[di + c] = plain;
      out[di + nc + c] = weighted;

      if (hasRange) {
        var low = double.infinity;
        var high = double.negativeInfinity;
        for (var k = 0, si = start; k < n; ++k, si += nc) {
          if (values[k0 + k] > 0 && line[si + colors] > 0) {
            final v = line[si + c];
            low = v < low ? v : low;
            high = v > high ? v : high;
          }
        }
        out[di + nc + colors + c] = low;
        out[di + nc + 2 * colors + c] = high;
      }
    }
  }
}

void _addRow(Float64List row, double weight, Float64List sum) {
  for (var i = 0, n = sum.length; i < n; ++i) {
    sum[i] += row[i] * weight;
  }
}

void _addRangeRow(Float64List row, double weight, int sums, int colors,
    int planes, Float64List sum) {
  for (var start = 0; start < sum.length; start += planes) {
    for (var i = start; i < start + sums; ++i) {
      sum[i] += row[i] * weight;
    }
    if (weight > 0) {
      for (var i = start + sums; i < start + sums + colors; ++i) {
        final low = row[i];
        final high = row[i + colors];
        sum[i] = low < sum[i] ? low : sum[i];
        sum[i + colors] = high > sum[i + colors] ? high : sum[i + colors];
      }
    }
  }
}

void _divideByAlpha(Float64List sum, int w, int nc, int sums, int planes,
    bool hasRange, Float64List out) {
  final colors = nc - 1;
  for (var x = 0, si = 0, di = 0; x < w; ++x, si += planes, di += nc) {
    final alpha = sum[si + colors];
    for (var c = 0; c < colors; ++c) {
      // Fully transparent pixels keep the plain blend of their colors.
      var v = sum[si + c];
      if (alpha > 0) {
        v = sum[si + nc + c] / alpha;
        if (hasRange) {
          // Dividing by an alpha near 0 can give colors far from the visible
          // ones.
          final low = sum[si + sums + c];
          final high = sum[si + sums + colors + c];
          if (low <= high) {
            v = v < low
                ? low
                : v > high
                    ? high
                    : v;
          }
        }
      }
      out[di + c] = v;
    }
    out[di + colors] = alpha;
  }
}
