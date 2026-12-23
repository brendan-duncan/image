import 'dart:typed_data';

import '../color/color.dart';
import '../color/format.dart';
import '../image/image.dart';
import '../util/image_exception.dart';
import '../util/input_buffer.dart';
import '_guard_decode.dart';
import '_max_pixels.dart';
import 'decode_info.dart';
import 'decoder.dart';
import 'image_format.dart';

enum PnmFormat { invalid, pbm, pgm2, pgm5, ppm3, ppm6, pbm4 }

class PnmInfo extends DecodeInfo {
  // The width of the image canvas.
  @override
  int width = 0;

  /// The height of the image canvas.
  @override
  int height = 0;

  /// The suggested background color of the canvas.
  @override
  Color? backgroundColor;

  /// The number of frames that can be decoded.
  @override
  int numFrames = 1;
  PnmFormat format = PnmFormat.invalid;
}

/// Decode a PNM (PBM, PGM or PPM) image.
class PnmDecoder extends Decoder {
  PnmInfo? info;
  InputBuffer? input;

  /// The maximum number of pixels (width * height) of the image. Larger
  /// images throw an [ImageException]. A value <= 0 disables the limit.
  final int maxPixels;

  PnmDecoder({int? maxPixels})
      : maxPixels = maxPixels ?? Decoder.defaultMaxPixels;

  @override
  ImageFormat get format => ImageFormat.pnm;

  /// Is the given file a valid PNM image?
  @override
  bool isValidFile(Uint8List data) {
    input = InputBuffer(data);
    return _formatFromMagic(_getNextToken()) != PnmFormat.invalid;
  }

  @override
  Image? decode(Uint8List bytes, {int? frame}) =>
      guardDecode(() => _decode(bytes, frame: frame));

  Image? _decode(Uint8List bytes, {int? frame}) {
    if (startDecode(bytes) == null) {
      return null;
    }
    return decodeFrame(frame ?? 0);
  }

  @override
  DecodeInfo? startDecode(Uint8List bytes) =>
      guardDecode(() => _startDecode(bytes));

  DecodeInfo? _startDecode(Uint8List bytes) {
    input = InputBuffer(bytes);

    final format = _formatFromMagic(_getNextToken());
    if (format == PnmFormat.invalid) {
      input = null;
      return null;
    }
    info = PnmInfo()..format = format;

    info!.width = _parseNextInt();
    info!.height = _parseNextInt();

    if (info!.width < 1 || info!.height < 1) {
      input = null;
      info = null;
      return null;
    }
    checkPixels(info!.width, info!.height, maxPixels);

    return info;
  }

  @override
  int numFrames() => info != null ? 1 : 0;

  @override
  Image? decodeFrame(int frame) => guardDecode(() => _decodeFrame(frame));

  Image? _decodeFrame(int frame) {
    if (info == null) {
      return null;
    }

    final format = info!.format;
    final width = info!.width;
    final height = info!.height;

    // PBM: 1 is black and 0 is white.
    if (format == PnmFormat.pbm || format == PnmFormat.pbm4) {
      final image = Image(
          width: width, height: height, numChannels: 1, format: Format.uint1);
      if (format == PnmFormat.pbm4) {
        // Rows of bits, most significant first, each row padded to a byte.
        input!.skip(1);
        final rowBytes = (width + 7) >> 3;
        _checkLength(rowBytes * height);
        for (var y = 0; y < height; ++y) {
          final row = input!.readBytes(rowBytes);
          for (var x = 0; x < width; ++x) {
            final bit = (row[x >> 3] >> (7 - (x & 7))) & 1;
            image.setPixelRgb(x, y, 1 - bit, 0, 0);
          }
        }
      } else {
        // Every value is a single digit, with or without whitespace between.
        _checkLength(width * height);
        for (final p in image) {
          _skipSpace();
          if (input!.isEOS) {
            throw ImageException('Truncated PNM data');
          }
          p.r = input!.readByte() == 0x31 ? 0 : 1; // '1'
        }
      }
      return image;
    }

    final maxValue = _parseNextInt();
    if (maxValue <= 0 || maxValue > 65535) {
      return null;
    }

    final binary = format == PnmFormat.pgm5 || format == PnmFormat.ppm6;
    final numChannels =
        format == PnmFormat.pgm2 || format == PnmFormat.pgm5 ? 1 : 3;
    final wide = binary && maxValue > 255;

    if (binary) {
      // A single whitespace character separates the header from the data.
      input!.skip(1);
    }
    // Every value takes at least a byte, so less data than that is truncated.
    _checkLength(width * height * numChannels * (wide ? 2 : 1));

    final image = Image(
        width: width,
        height: height,
        numChannels: numChannels,
        format: formatFromMaxValue(maxValue));

    // Samples range from 0 to maxValue; scale them to the image format.
    final formatMax = image.maxChannelValue.toInt();
    int readValue() {
      final v = binary
          ? wide
              ? (input!.readByte() << 8) | input!.readByte()
              : input!.readByte()
          : _parseNextInt();
      final c = v < 0 ? 0 : (v > maxValue ? maxValue : v);
      return maxValue == formatMax
          ? c
          : (c * formatMax + (maxValue >> 1)) ~/ maxValue;
    }

    for (final p in image) {
      if (numChannels == 1) {
        p.r = readValue();
      } else {
        final r = readValue();
        final g = readValue();
        final b = readValue();
        p.setRgb(r, g, b);
      }
    }
    return image;
  }

  void _checkLength(int bytes) {
    if (input!.length < bytes) {
      throw ImageException('Truncated PNM data');
    }
  }

  /// Chooses an unsigned sample format for the header value [maxValue], using
  /// up to 16 bits per channel.
  Format formatFromMaxValue(int maxValue) {
    if (maxValue > 255) {
      return Format.uint16;
    }
    if (maxValue > 15) {
      return Format.uint8;
    }
    if (maxValue > 3) {
      return Format.uint4;
    }
    if (maxValue > 1) {
      return Format.uint2;
    }
    return Format.uint1;
  }

  static PnmFormat _formatFromMagic(String tk) {
    switch (tk) {
      case 'P1':
        return PnmFormat.pbm;
      case 'P2':
        return PnmFormat.pgm2;
      case 'P3':
        return PnmFormat.ppm3;
      case 'P4':
        return PnmFormat.pbm4;
      case 'P5':
        return PnmFormat.pgm5;
      case 'P6':
        return PnmFormat.ppm6;
      default:
        return PnmFormat.invalid;
    }
  }

  int _parseNextInt() => int.tryParse(_getNextToken()) ?? 0;

  static bool _isSpace(int c) => c == 0x20 || (c >= 0x09 && c <= 0x0d);

  // Skips whitespace and comments, which run from '#' to the end of the line.
  void _skipSpace() {
    final inp = input!;
    while (!inp.isEOS) {
      final c = inp[0];
      if (c == 0x23) {
        // '#'
        while (!inp.isEOS && inp[0] != 0x0a && inp[0] != 0x0d) {
          inp.offset++;
        }
      } else if (_isSpace(c)) {
        inp.offset++;
      } else {
        break;
      }
    }
  }

  // Reads the next header token, leaving the input at the character after it.
  String _getNextToken() {
    if (input == null) {
      return '';
    }
    _skipSpace();
    final inp = input!;
    final codes = <int>[];
    while (!inp.isEOS && codes.length < 20) {
      final c = inp[0];
      if (_isSpace(c) || c == 0x23) {
        break;
      }
      codes.add(c);
      inp.offset++;
    }
    return String.fromCharCodes(codes);
  }
}
