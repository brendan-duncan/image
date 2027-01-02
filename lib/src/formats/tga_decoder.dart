import 'dart:typed_data';

import '../image/image.dart';
import '../image/palette.dart';
import '../transform/flip.dart';
import '../util/input_buffer.dart';
import '_guard_decode.dart';
import '_max_pixels.dart';
import 'decode_info.dart';
import 'decoder.dart';
import 'image_format.dart';
import 'tga/tga_info.dart';

/// Decode a TGA image. This supports palette, RGB(A) and grayscale images,
/// uncompressed or with RLE compression.
class TgaDecoder extends Decoder {
  TgaInfo? info;
  late InputBuffer input;

  /// The maximum number of pixels (width * height) of the image. Larger
  /// images throw an ImageException. A value <= 0 disables the limit.
  final int maxPixels;

  TgaDecoder({int? maxPixels})
      : maxPixels = maxPixels ?? Decoder.defaultMaxPixels;

  @override
  ImageFormat get format => ImageFormat.tga;

  /// Is the given file a valid TGA image?
  @override
  bool isValidFile(Uint8List data) {
    final input = InputBuffer(data);

    info = TgaInfo();
    info!.read(input);
    return info!.isValid();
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
    info = TgaInfo();
    input = InputBuffer(bytes);

    final header = input.readBytes(18);
    info!.read(header);
    if (!info!.isValid() || info!.width < 1 || info!.height < 1) {
      return null;
    }

    input.skip(info!.idLength);

    // Decode colormap
    if (info!.hasColorMap) {
      final size = info!.colorMapLength * (info!.colorMapDepth >> 3);
      info!.colorMap = input.readBytes(size).toUint8List();
    }

    info!.imageOffset = input.offset;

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

    checkPixels(info!.width, info!.height, maxPixels);
    Image? image;
    if (info!.imageType == TgaImageType.rgb) {
      image = _decodeRgb();
    } else if (info!.imageType == TgaImageType.rgbRle ||
        info!.imageType == TgaImageType.paletteRle) {
      image = _decodeRle();
    } else if (info!.imageType == TgaImageType.palette) {
      image = _decodeRgb();
    } else if (info!.imageType == TgaImageType.gray ||
        info!.imageType == TgaImageType.grayRle) {
      image = _decodeGray();
    }

    if (image == null) {
      return null;
    }

    switch (info!.screenOrigin) {
      case 1:
        return flipHorizontal(image);
      case 2:
        return flipVertical(image);
      case 3:
        return flipHorizontalVertical(image);
    }

    return image;
  }

  void _decodeColorMap(Uint8List colorMap, Palette palette) {
    final cm = InputBuffer(colorMap);
    if (info!.colorMapDepth == 16) {
      for (var i = 0; i < info!.colorMapLength; ++i) {
        final color = cm.readUint16();
        final r = (color & 0x7c00) >> 7;
        final g = (color & 0x3e0) >> 2;
        final b = (color & 0x1f) << 3;
        final a = (color & 0x8000) != 0 ? 0 : 255;
        palette
          ..setRed(i, r)
          ..setGreen(i, g)
          ..setBlue(i, b)
          ..setAlpha(i, a);
      }
    } else {
      final hasAlpha = info!.colorMapDepth == 32;
      for (var i = 0; i < info!.colorMapLength; ++i) {
        final b = cm.readByte();
        final g = cm.readByte();
        final r = cm.readByte();
        final a = hasAlpha ? cm.readByte() : 255;
        palette
          ..setRed(i, r)
          ..setGreen(i, g)
          ..setBlue(i, b)
          ..setAlpha(i, a);
      }
    }
  }

  // Grayscale images have 8 bits per pixel, or 16 bits with an alpha channel.
  Image? _decodeGray() {
    final bpp = info!.pixelDepth;
    if (bpp != 8 && bpp != 16) {
      return null;
    }

    input.offset = info!.imageOffset;

    final isRle = info!.imageType == TgaImageType.grayRle;
    final hasAlpha = bpp == 16;
    final image = Image(
        width: info!.width,
        height: info!.height,
        numChannels: hasAlpha ? 2 : 1);

    final w = image.width;
    final numPixels = w * image.height;
    var i = 0;
    while (i < numPixels) {
      // Uncompressed data is read like one packet of literal pixels.
      final c = isRle ? input.readByte() : 0;
      final count = isRle ? (c & 0x7f) + 1 : numPixels;
      final isRun = (c & 0x80) != 0;
      var l = 0;
      var a = 255;
      for (var j = 0; j < count && i < numPixels; ++j, ++i) {
        if (j == 0 || !isRun) {
          l = input.readByte();
          a = hasAlpha ? input.readByte() : 255;
        }
        image.setPixelRgba(i % w, image.height - 1 - i ~/ w, l, l, l, a);
      }
    }

    return image;
  }

  Image? _decodeRle() {
    final bpp = info!.pixelDepth;
    final hasAlpha = bpp == 16 || bpp == 32;
    final image = Image(
        width: info!.width,
        height: info!.height,
        numChannels: hasAlpha ? 4 : 3,
        withPalette: info!.hasColorMap);

    const rleBit = 0x80;
    const rleMask = 0x7f;

    if (image.palette != null) {
      _decodeColorMap(info!.colorMap!, image.palette!);
    }

    final w = image.width;
    final h = image.height;
    var y = h - 1;
    var x = 0;
    while (!input.isEOS && y >= 0) {
      final c = input.readByte();
      final count = (c & rleMask) + 1;

      if ((c & rleBit) != 0) {
        if (bpp == 8) {
          final r = input.readByte();
          for (var i = 0; i < count; ++i) {
            image.setPixelR(x++, y, r);
            if (x >= w) {
              x = 0;
              y--;
              if (y < 0) {
                break;
              }
            }
          }
        } else if (bpp == 16) {
          final color = input.readUint16();
          final r = (color & 0x7c00) >> 7;
          final g = (color & 0x3e0) >> 2;
          final b = (color & 0x1f) << 3;
          final a = (color & 0x8000) != 0 ? 0 : 255;
          for (var i = 0; i < count; ++i) {
            image.setPixelRgba(x++, y, r, g, b, a);
            if (x >= w) {
              x = 0;
              y--;
              if (y < 0) {
                break;
              }
            }
          }
        } else {
          final b = input.readByte();
          final g = input.readByte();
          final r = input.readByte();
          final a = hasAlpha ? input.readByte() : 255;
          for (var i = 0; i < count; ++i) {
            image.setPixelRgba(x++, y, r, g, b, a);
            if (x >= w) {
              x = 0;
              y--;
              if (y < 0) {
                break;
              }
            }
          }
        }
      } else {
        if (bpp == 8) {
          for (var i = 0; i < count; ++i) {
            final r = input.readByte();
            image.setPixelR(x++, y, r);
            if (x >= w) {
              x = 0;
              y--;
              if (y < 0) {
                break;
              }
            }
          }
        } else if (bpp == 16) {
          for (var i = 0; i < count; ++i) {
            final color = input.readUint16();
            final r = (color & 0x7c00) >> 7;
            final g = (color & 0x3e0) >> 2;
            final b = (color & 0x1f) << 3;
            final a = (color & 0x8000) != 0 ? 0 : 255;
            image.setPixelRgba(x++, y, r, g, b, a);
            if (input.isEOS) {
              break;
            }
            if (x >= w) {
              x = 0;
              y--;
              if (y < 0) {
                break;
              }
            }
          }
        } else {
          for (var i = 0; i < count; ++i) {
            final b = input.readByte();
            final g = input.readByte();
            final r = input.readByte();
            final a = hasAlpha ? input.readByte() : 255;
            image.setPixelRgba(x++, y, r, g, b, a);
            if (x >= w) {
              x = 0;
              y--;
              if (y < 0) {
                break;
              }
            }
          }
        }
      }

      if (x >= w) {
        x = 0;
        y--;
        if (y < 0) {
          break;
        }
      }
    }

    return image;
  }

  Image? _decodeRgb() {
    input.offset = info!.imageOffset;

    final bpp = info!.pixelDepth;
    final hasAlpha = bpp == 16 ||
        bpp == 32 ||
        (info!.hasColorMap &&
            (info!.colorMapDepth == 16 || info!.colorMapDepth == 32));

    final image = Image(
        width: info!.width,
        height: info!.height,
        numChannels: hasAlpha ? 4 : 3,
        withPalette: info!.hasColorMap);

    if (info!.hasColorMap) {
      _decodeColorMap(info!.colorMap!, image.palette!);
    }

    if (bpp == 8) {
      for (var y = image.height - 1; y >= 0; --y) {
        for (var x = 0; x < image.width; ++x) {
          final index = input.readByte();
          image.setPixelR(x, y, index);
        }
      }
    } else if (bpp == 16) {
      for (var y = image.height - 1; y >= 0; --y) {
        for (var x = 0; x < image.width; ++x) {
          final color = input.readUint16();
          final r = (color & 0x7c00) >> 7;
          final g = (color & 0x3e0) >> 2;
          final b = (color & 0x1f) << 3;
          final a = (color & 0x8000) != 0 ? 0 : 255;
          image.setPixelRgba(x, y, r, g, b, a);
        }
      }
    } else {
      for (var y = image.height - 1; y >= 0; --y) {
        for (var x = 0; x < image.width; ++x) {
          final b = input.readByte();
          final g = input.readByte();
          final r = input.readByte();
          final a = hasAlpha ? input.readByte() : 255;
          image.setPixelRgba(x, y, r, g, b, a);
        }
      }
    }

    return image;
  }
}
