import 'dart:math' show min;
import 'dart:typed_data';

import '../../exif/exif_data.dart';
import '../../image/image.dart';
import '../../util/image_exception.dart';
import 'jpeg_color_mode.dart';
import 'jpeg_data.dart';

// Clamps a fixed point (x.8) color value v to [0, 255] as
// _clip[(v + _clipBias) >> 8]. The bias keeps the shifted value non-negative,
// so this is safe from dart2js's unsigned shifts.
const _clipBias = 256 << 8;
final _clip = Uint8List(768)
  ..setRange(256, 512, List<int>.generate(256, (i) => i))
  ..fillRange(512, 768, 255);

/// Converts the decoded component lines of a JPEG to an RGB or RGBA [Image],
/// baking in the EXIF orientation. The rows can be converted in bands, as
/// they're decoded.
class JpegImageWriter {
  final JpegData jpeg;
  final int w;
  final int h;
  late final Image image;
  late final Uint8List _data;
  // The byte offset of source pixel (x, y) in the oriented image is
  // _start + x * _xStep + y * _yStep.
  late final int _start;
  late final int _xStep;
  late final int _yStep;
  // Color mode of the JPEG components.
  late final JpegColorMode _colorMode;
  // Whether chroma components are upsampled with libjpeg's triangle filter.
  // At 1/8 scale box upsampling is used instead. (When scaling, libjpeg 7+
  // and libjpeg-turbo scale chroma up in the inverse DCT, which the triangle
  // filter at 1/2 and 1/4 scale and box upsampling at 1/8 only approximate.)
  late final bool _fancyUpsampling;
  // Reusable upsampled row buffers, one per component.
  final List<Uint8List?> _rowBuffers;
  // Current upsampled rows, one per component.
  final List<Uint8List?> _currentRows;
  // Last component lines from the previous band, for vertical upsampling.
  final List<Uint8List?> _previousLines;
  // Current lines of a row deferred until the next band is decoded.
  final List<Uint8List?> _pendingLines;
  // The deferred row, or -1 if none.
  int _pendingRow = -1;

  JpegImageWriter(this.jpeg)
      : w = jpeg.scaledWidth,
        h = jpeg.scaledHeight,
        _rowBuffers = List<Uint8List?>.filled(jpeg.components.length, null),
        _currentRows = List<Uint8List?>.filled(jpeg.components.length, null),
        _previousLines = List<Uint8List?>.filled(jpeg.components.length, null),
        _pendingLines = List<Uint8List?>.filled(jpeg.components.length, null) {
    final orientation =
        jpeg.exif.imageIfd.hasOrientation ? jpeg.exif.imageIfd.orientation! : 0;

    final flipWidthHeight = orientation >= 5 && orientation <= 8;
    final width = flipWidthHeight ? h : w;
    final height = flipWidthHeight ? w : h;

    final colorMode = jpeg.colorMode;
    if (colorMode == null) {
      throw ImageException('Unsupported color mode');
    }
    _colorMode = colorMode;
    _fancyUpsampling = jpeg.fancyUpsampling && jpeg.scale != 8;
    final channels = colorMode == JpegColorMode.grayscaleAlpha ||
            colorMode == JpegColorMode.rgba
        ? 4
        : 3;

    image = Image(width: width, height: height, numChannels: channels)
      ..exif = ExifData.from(jpeg.exif)
      ..exif.imageIfd.orientation = null
      ..iccProfile = jpeg.iccProfile;

    _data = image.data!.toUint8List();
    final stride = image.data!.rowStride;
    final w1 = w - 1;
    final h1 = h - 1;

    switch (orientation) {
      case 2: // flip horizontal
        _start = w1 * channels;
        _xStep = -channels;
        _yStep = stride;
        break;
      case 3: // rotate 180
        _start = h1 * stride + w1 * channels;
        _xStep = -channels;
        _yStep = -stride;
        break;
      case 4: // flip vertical
        _start = h1 * stride;
        _xStep = channels;
        _yStep = -stride;
        break;
      case 5: // transpose
        _start = 0;
        _xStep = stride;
        _yStep = channels;
        break;
      case 6: // rotate 90 clockwise
        _start = h1 * channels;
        _xStep = stride;
        _yStep = -channels;
        break;
      case 7: // transverse
        _start = w1 * stride + h1 * channels;
        _xStep = -stride;
        _yStep = -channels;
        break;
      case 8: // rotate 270 clockwise
        _start = w1 * stride;
        _xStep = -stride;
        _yStep = channels;
        break;
      default:
        _start = 0;
        _xStep = channels;
        _yStep = stride;
        break;
    }
  }

  // Gets a reusable full-width row buffer for a component.
  Uint8List _getRowBuffer(int index) {
    var buffer = _rowBuffers[index];
    if (buffer == null || buffer.length != w) {
      buffer = Uint8List(w);
      _rowBuffers[index] = buffer;
    }
    return buffer;
  }

  // Upsamples the component lines for output row [y]. Returns false when a
  // vertical neighbor row isn't decoded yet, so the caller can defer the row
  // until the next band.
  bool _buildComponentRows(int y, [List<Uint8List?>? pendingLines]) {
    final components = jpeg.components;
    for (var ci = 0; ci < components.length; ++ci) {
      final c = components[ci];
      final hShift = c.hScaleShift;
      final vShift = c.vScaleShift;
      final lines = c.lines;
      final currentRowIndex = y >> vShift;
      final currentLine = pendingLines != null && pendingLines[ci] != null
          ? pendingLines[ci]
          : lines[currentRowIndex];
      if (currentLine == null) {
        return false;
      }

      if (vShift == 0 && hShift == 0) {
        _currentRows[ci] = currentLine;
        continue;
      }

      final out = _getRowBuffer(ci);
      final dw = hShift == 1 ? min(currentLine.length, (w / 2).ceil()) : 0;
      final fancyH = _fancyUpsampling && hShift == 1 && dw > 2;
      final fancyV = _fancyUpsampling && vShift == 1 && (hShift == 0 || fancyH);

      if (vShift == 0) {
        if (fancyH) {
          for (var col = 0; col < dw; ++col) {
            final x = col << 1;
            final cur = currentLine[col] * 3;
            if (x < w) {
              final left = col > 0 ? currentLine[col - 1] : currentLine[col];
              out[x] = (cur + left + 1) >> 2;
            }
            if (x + 1 < w) {
              final right =
                  col + 1 < dw ? currentLine[col + 1] : currentLine[col];
              out[x + 1] = (cur + right + 2) >> 2;
            }
          }
        } else {
          for (var x = 0; x < w; ++x) {
            out[x] = currentLine[x >> hShift];
          }
        }
      } else if (fancyV) {
        final compHeight = (h / 2).ceil();
        final odd = (y & 1) == 1;
        final neighborIndex = odd ? currentRowIndex + 1 : currentRowIndex - 1;
        var neighborLine = neighborIndex < 0 || neighborIndex >= compHeight
            ? currentLine
            : lines[neighborIndex];
        if (neighborLine == null && !odd) {
          neighborLine = _previousLines[ci];
        }
        if (neighborLine == null) {
          if (pendingLines != null) {
            neighborLine = currentLine;
          } else {
            return false;
          }
        }

        if (hShift == 0) {
          final bias = odd ? 2 : 1;
          for (var x = 0; x < w; ++x) {
            out[x] = (currentLine[x] * 3 + neighborLine[x] + bias) >> 2;
          }
        } else {
          for (var col = 0; col < dw; ++col) {
            final x = col << 1;
            final cur = currentLine[col] * 3 + neighborLine[col];
            if (x < w) {
              final left = col > 0
                  ? currentLine[col - 1] * 3 + neighborLine[col - 1]
                  : cur;
              out[x] = (cur * 3 + left + 8) >> 4;
            }
            if (x + 1 < w) {
              final right = col + 1 < dw
                  ? currentLine[col + 1] * 3 + neighborLine[col + 1]
                  : cur;
              out[x + 1] = (cur * 3 + right + 7) >> 4;
            }
          }
        }
      } else {
        for (var x = 0; x < w; ++x) {
          out[x] = currentLine[x >> hShift];
        }
      }

      _currentRows[ci] = out;
    }
    return true;
  }

  // Saves the component lines needed to finish drawing a deferred row.
  void _savePendingRow(int y) {
    final components = jpeg.components;
    for (var ci = 0; ci < components.length; ++ci) {
      final c = components[ci];
      final line = c.lines[y >> c.vScaleShift];
      _pendingLines[ci] = line == null ? null : Uint8List.fromList(line);
    }
    _pendingRow = y;
  }

  // Converts and writes the current upsampled rows to output row [y].
  void _writeCurrentRow(int y) {
    final rowStart = _start + y * _yStep;
    switch (_colorMode) {
      case JpegColorMode.grayscale:
        final line1 = _currentRows[0]!;
        var di = rowStart;
        for (var x = 0; x < w; x++, di += _xStep) {
          final cy = line1[x];
          _data[di] = cy;
          _data[di + 1] = cy;
          _data[di + 2] = cy;
        }
        break;
      case JpegColorMode.grayscaleAlpha:
        final line1 = _currentRows[0]!;
        final line2 = _currentRows[1]!;
        var di = rowStart;
        for (var x = 0; x < w; x++, di += _xStep) {
          final cy = line1[x];
          _data[di] = cy;
          _data[di + 1] = cy;
          _data[di + 2] = cy;
          _data[di + 3] = line2[x];
        }
        break;
      case JpegColorMode.rgb:
        final line1 = _currentRows[0]!;
        final line2 = _currentRows[1]!;
        final line3 = _currentRows[2]!;
        var di = rowStart;
        for (var x = 0; x < w; x++, di += _xStep) {
          _data[di] = line1[x];
          _data[di + 1] = line2[x];
          _data[di + 2] = line3[x];
        }
        break;
      case JpegColorMode.yCbCr:
        final line1 = _currentRows[0]!;
        final line2 = _currentRows[1]!;
        final line3 = _currentRows[2]!;
        final clip = _clip;
        var di = rowStart;
        for (var x = 0; x < w; x++, di += _xStep) {
          final cy = (line1[x] << 8) + _clipBias;
          final cb = line2[x] - 128;
          final cr = line3[x] - 128;
          _data[di] = clip[(cy + 359 * cr) >> 8];
          _data[di + 1] = clip[(cy - 88 * cb - 183 * cr) >> 8];
          _data[di + 2] = clip[(cy + 454 * cb) >> 8];
        }
        break;
      case JpegColorMode.rgba:
        final line1 = _currentRows[0]!;
        final line2 = _currentRows[1]!;
        final line3 = _currentRows[2]!;
        final line4 = _currentRows[3]!;
        var di = rowStart;
        for (var x = 0; x < w; x++, di += _xStep) {
          _data[di] = line1[x];
          _data[di + 1] = line2[x];
          _data[di + 2] = line3[x];
          _data[di + 3] = line4[x];
        }
        break;
      case JpegColorMode.cmyk:
        final line1 = _currentRows[0]!;
        final line2 = _currentRows[1]!;
        final line3 = _currentRows[2]!;
        final line4 = _currentRows[3]!;
        var di = rowStart;
        for (var x = 0; x < w; x++, di += _xStep) {
          final c = line1[x];
          final m = line2[x];
          final y = line3[x];
          final k = line4[x];
          final kInv = 255 - k;
          _data[di] = (((255 - c) * kInv) / 255).round();
          _data[di + 1] = (((255 - m) * kInv) / 255).round();
          _data[di + 2] = (((255 - y) * kInv) / 255).round();
        }
        break;
      case JpegColorMode.adobeCmyk:
        final line1 = _currentRows[0]!;
        final line2 = _currentRows[1]!;
        final line3 = _currentRows[2]!;
        final line4 = _currentRows[3]!;
        var di = rowStart;
        for (var x = 0; x < w; x++, di += _xStep) {
          final ck = line4[x];
          _data[di] = (line1[x] * ck) >> 8;
          _data[di + 1] = (line2[x] * ck) >> 8;
          _data[di + 2] = (line3[x] * ck) >> 8;
        }
        break;
      case JpegColorMode.adobeYcck:
        final line1 = _currentRows[0]!;
        final line2 = _currentRows[1]!;
        final line3 = _currentRows[2]!;
        final line4 = _currentRows[3]!;
        final clip = _clip;
        var di = rowStart;
        for (var x = 0; x < w; x++, di += _xStep) {
          final cyScaled = (line1[x] << 8) + _clipBias;
          final cb = line2[x] - 128;
          final cr = line3[x] - 128;
          final cc = 255 - clip[(cyScaled + 359 * cr) >> 8];
          final cm = 255 - clip[(cyScaled - 88 * cb - 183 * cr) >> 8];
          final cy = 255 - clip[(cyScaled + 454 * cb) >> 8];
          final ck = line4[x];
          _data[di] = (cc * ck) >> 8;
          _data[di + 1] = (cm * ck) >> 8;
          _data[di + 2] = (cy * ck) >> 8;
        }
        break;
    }
  }

  /// Converts the source rows [y0, y1).
  void writeRows(int y0, int y1) {
    if (_pendingRow >= 0) {
      final pendingRow = _pendingRow;
      _pendingRow = -1;
      if (_buildComponentRows(pendingRow, _pendingLines)) {
        _writeCurrentRow(pendingRow);
      }
      _pendingLines.fillRange(0, _pendingLines.length, null);
    }

    for (var y = y0; y < y1; ++y) {
      if (!_buildComponentRows(y)) {
        _savePendingRow(y);
        break;
      }
      _writeCurrentRow(y);
    }

    // Keep the last row of each vertically subsampled component for the next
    // band, since streaming clears the band's line buffers.
    if (_fancyUpsampling && y1 < h) {
      final components = jpeg.components;
      final lastY = y1 - 1;
      for (var ci = 0; ci < components.length; ++ci) {
        final c = components[ci];
        if (c.vScaleShift == 1) {
          final line = c.lines[lastY >> 1];
          _previousLines[ci] = line == null ? null : Uint8List.fromList(line);
        }
      }
    }
  }
}

/// Converts the decoded component lines of [jpeg] to an RGB [Image], baking
/// in the EXIF orientation.
Image getImageFromJpeg(JpegData jpeg) {
  final writer = JpegImageWriter(jpeg)..writeRows(0, jpeg.scaledHeight);
  return writer.image;
}
