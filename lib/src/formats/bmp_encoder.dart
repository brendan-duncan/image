import 'dart:typed_data';

import '../color/format.dart';
import '../image/image.dart';
import '../image/palette_uint8.dart';
import '../image/pixel.dart';
import '../util/output_buffer.dart';
import '_check_encode.dart';
import 'bmp/bmp_info.dart';
import 'encoder.dart';

/// Encode a BMP image.
class BmpEncoder extends Encoder {
  /*int _roundToMultiple(int x) {
    final y = x & 0x3;
    if (y == 0) {
      return x;
    }
    return x + 4 - y;
  }*/

  @override
  Uint8List encode(Image image, {bool singleFrame = false}) {
    checkEncode(image);
    final nc = image.numChannels;
    var palette = image.palette;
    final format = image.format;

    if (format == Format.uint1 && nc == 1 && palette == null) {
      // add palette
      palette = PaletteUint8(2, 3)
        ..setRgb(0, 0, 0, 0)
        ..setRgb(1, 255, 255, 255);
    } else if (format == Format.uint1 && nc == 2) {
      // => uint2 palette
      image = image.convert(
          format: Format.uint2, numChannels: 1, withPalette: true);
      palette = image.palette;
    } else if (format == Format.uint1 && nc == 3 && palette == null) {
      // => uint4 palette
      image = image.convert(format: Format.uint4, withPalette: true);
      palette = image.palette;
    } else if (format == Format.uint1 && nc == 4) {
      // => uint8,4 - only 32bpp supports alpha
      image = image.convert(format: Format.uint8, numChannels: 4);
    } else if (format == Format.uint2 && nc == 1 && palette == null) {
      // => uint2 palette
      image = image.convert(format: Format.uint2, withPalette: true);
      palette = image.palette;
    } else if (format == Format.uint2 && nc == 2) {
      // => uint8 palette
      image = image.convert(format: Format.uint8, withPalette: true);
      palette = image.palette;
    } else if (format == Format.uint2 && nc == 3 && palette == null) {
      // => uint8 palette
      image = image.convert(format: Format.uint8, withPalette: true);
      palette = image.palette;
    } else if (format == Format.uint2 && nc == 4) {
      // => uint8 palette
      image = image.convert(format: Format.uint8, withPalette: true);
      palette = image.palette;
    } else if (format == Format.uint4 && nc == 1 && palette == null) {
      // => uint8 palette
      image = image.convert(format: Format.uint8, withPalette: true);
      palette = image.palette;
    } else if (format == Format.uint4 && nc == 2) {
      // => uint8,3
      image = image.convert(format: Format.uint8, numChannels: 3);
    } else if (format == Format.uint4 && nc == 3 && palette == null) {
      // => uint8,3
      image = image.convert(format: Format.uint8, numChannels: 3);
    } else if (format == Format.uint4 && nc == 4) {
      // => uint8,4
      image = image.convert(format: Format.uint8, numChannels: 4);
    } else if (format == Format.uint8 && nc == 1 && palette == null) {
      // Written as is: the grayscale values index the gray palette that's
      // written when there is no palette.
    } else if (format == Format.uint8 && nc == 2) {
      // => uint8,4
      // A 2 channel image is grayscale+alpha, and BMP has no grayscale+alpha
      // form, so the alpha is kept by widening to RGBA rather than dropped.
      image = image.convert(format: Format.uint8, numChannels: 4);
    } else if (image.isHdrFormat) {
      // => uint8,[1,3,4], widening grayscale+alpha to RGBA as for uint8
      image =
          image.convert(format: Format.uint8, numChannels: nc == 2 ? 4 : null);
    } else if (image.hasPalette && image.numChannels == 4) {
      image = image.convert(numChannels: 4);
    }

    var bpp = image.bitsPerChannel * image.data!.numChannels;
    if (bpp == 12) {
      bpp = 16;
    }

    // Only 16- and 32-bit BMPs use bitfields, in red, green, blue, alpha order.
    final masks = switch (bpp) {
      16 => const [0x0f00, 0x00f0, 0x000f, 0xf000],
      32 => const [0x00ff0000, 0x0000ff00, 0x000000ff, 0xff000000],
      _ => null,
    };
    final compression =
        masks == null ? BmpCompression.none : BmpCompression.bitfields;

    final imageStride = image.rowStride;
    final fileStride = ((image.width * bpp + 31) ~/ 32) * 4;
    final rowPaddingSize = fileStride - imageStride;
    final rowPadding =
        rowPaddingSize > 0 ? List<int>.filled(rowPaddingSize, 0) : null;

    final implicitPaletteSize = bpp >= 1 && bpp <= 8 ? 1 << bpp : 0;

    final imageFileSize = fileStride * image.height;
    final headerInfoSize = bpp > 8 ? 124 : 40;
    final headerSize = headerInfoSize + 14;
    final paletteSize = implicitPaletteSize * 4;
    final origImageOffset = headerSize + paletteSize;
    final imageOffset = origImageOffset;
    //final imageOffset = _roundToMultiple(origImageOffset);
    final gapSize = imageOffset - origImageOffset;
    final fileSize = imageFileSize + headerSize + paletteSize + gapSize;

    const sRgb = 0x73524742;

    final out = OutputBuffer(size: fileSize)
      ..writeUint16(BmpFileHeader.signature)
      ..writeUint32(fileSize)
      ..writeUint32(0) // reserved
      ..writeUint32(imageOffset) // offset to image data
      ..writeUint32(headerInfoSize)
      ..writeUint32(image.width)
      ..writeUint32(image.height)
      ..writeUint16(1) // planes
      ..writeUint16(bpp) // bits per pixel
      ..writeUint32(compression.index) // compression
      ..writeUint32(imageFileSize)
      ..writeUint32(11811) // hr
      ..writeUint32(11811) // vr
      ..writeUint32(bpp == 8 ? 256 : 0) // totalColors
      ..writeUint32(bpp == 8 ? 256 : 0); // importantColors

    if (bpp > 8) {
      for (final mask in masks ?? const [0, 0, 0, 0]) {
        out.writeUint32(mask);
      }
      out
        ..writeUint32(sRgb) // CSType
        ..writeUint32(0) // endpoints.red.x
        ..writeUint32(0) // endpoints.red.y
        ..writeUint32(0) // endpoints.red.z
        ..writeUint32(0) // endpoints.green.x
        ..writeUint32(0) // endpoints.green.y
        ..writeUint32(0) // endpoints.green.z
        ..writeUint32(0) // endpoints.blue.x
        ..writeUint32(0) // endpoints.blue.y
        ..writeUint32(0) // endpoints.blue.z
        ..writeUint32(0) // gammaRed
        ..writeUint32(0) // gammaGreen
        ..writeUint32(0) // gammaBlue
        ..writeUint32(2) // intent LCS_GM_GRAPHICS
        ..writeUint32(0) // profileData
        ..writeUint32(0) // profileSize
        ..writeUint32(0); // reserved
    }

    if (bpp == 1 || bpp == 2 || bpp == 4 || bpp == 8) {
      if (palette != null) {
        //final palette = image.palette!;
        final l = palette.numColors > implicitPaletteSize
            ? implicitPaletteSize
            : palette.numColors;
        var pi = 0;
        for (pi = 0; pi < l; ++pi) {
          out
            ..writeByte(palette.getBlue(pi).toInt())
            ..writeByte(palette.getGreen(pi).toInt())
            ..writeByte(palette.getRed(pi).toInt())
            ..writeByte(0);
        }
        for (; pi < implicitPaletteSize; ++pi) {
          out
            ..writeByte(0)
            ..writeByte(0)
            ..writeByte(0)
            ..writeByte(0);
        }
      } else {
        if (bpp == 1) {
          out
            ..writeByte(0)
            ..writeByte(0)
            ..writeByte(0)
            ..writeByte(0)
            ..writeByte(255)
            ..writeByte(255)
            ..writeByte(255)
            ..writeByte(0);
        } else if (bpp == 2) {
          for (var pi = 0; pi < 4; ++pi) {
            final v = pi * 85;
            out
              ..writeByte(v)
              ..writeByte(v)
              ..writeByte(v)
              ..writeByte(0);
          }
        } else if (bpp == 4) {
          for (var pi = 0; pi < 16; ++pi) {
            final v = pi * 17;
            out
              ..writeByte(v)
              ..writeByte(v)
              ..writeByte(v)
              ..writeByte(0);
          }
        } else if (bpp == 8) {
          for (var pi = 0; pi < 256; ++pi) {
            out
              ..writeByte(pi)
              ..writeByte(pi)
              ..writeByte(pi)
              ..writeByte(0);
          }
        }
      }
    }

    // image data must be aligned to a 4 byte alignment. Pad the remaining
    // bytes until the image starts.
    var gap1 = gapSize;
    while (gap1-- > 0) {
      out.writeByte(0);
    }

    // Write image data
    if (bpp == 1 || bpp == 2 || bpp == 4 || bpp == 8) {
      var offset = image.lengthInBytes - imageStride;
      final h = image.height;
      for (var y = 0; y < h; ++y) {
        final bytes = Uint8List.view(image.buffer, offset, imageStride);

        if (bpp == 1) {
          out.writeBytes(bytes);
        } else if (bpp == 2) {
          final l = bytes.length;
          for (var xi = 0; xi < l; ++xi) {
            final b = bytes[xi];
            final left = b >> 4;
            final right = b & 0x0f;
            final rb = (right << 4) | left;
            out.writeByte(rb);
          }
        } else if (bpp == 4) {
          final l = bytes.length;
          for (var xi = 0; xi < l; ++xi) {
            final b = bytes[xi];
            final b1 = b >> 4;
            final b2 = b & 0x0f;
            final rb = (b1 << 4) | b2;
            out.writeByte(rb);
          }
        } else {
          out.writeBytes(bytes);
        }

        if (rowPadding != null) {
          out.writeBytes(rowPadding);
        }

        offset -= imageStride;
      }

      return out.getBytes();
    }

    final hasAlpha = image.numChannels == 4;
    final h = image.height;
    final w = image.width;
    if (bpp == 16) {
      Pixel? p;
      for (var y = h - 1; y >= 0; --y) {
        p = image.getPixel(0, y, p);
        for (var x = 0; x < w; ++x) {
          out
            ..writeByte((p.g.toInt() << 4) | p.b.toInt())
            ..writeByte((p.a.toInt() << 4) | p.r.toInt());
          p.moveNext();
        }
        if (rowPadding != null) {
          out.writeBytes(rowPadding);
        }
      }
    } else {
      // Rows are stored bottom to top, as BGR(A).
      final bytesPerPixel = hasAlpha ? 4 : 3;
      final row = Uint8List(w * bytesPerPixel);
      if (image.format == Format.uint8 && !image.hasPalette) {
        final data = image.toUint8List();
        final stride = image.data!.rowStride;
        final nc = image.numChannels;
        for (var y = h - 1; y >= 0; --y) {
          for (var i = 0, s = y * stride; i < row.length; s += nc) {
            row[i++] = data[s + 2];
            row[i++] = data[s + 1];
            row[i++] = data[s];
            if (hasAlpha) {
              row[i++] = data[s + 3];
            }
          }
          out.writeBytes(row);
          if (rowPadding != null) {
            out.writeBytes(rowPadding);
          }
        }
      } else {
        Pixel? p;
        for (var y = h - 1; y >= 0; --y) {
          p = image.getPixel(0, y, p);
          for (var x = 0, i = 0; x < w; ++x) {
            row[i++] = p.b as int;
            row[i++] = p.g as int;
            row[i++] = p.r as int;
            if (hasAlpha) {
              row[i++] = p.a as int;
            }
            p.moveNext();
          }
          out.writeBytes(row);
          if (rowPadding != null) {
            out.writeBytes(rowPadding);
          }
        }
      }
    }

    return out.getBytes();
  }
}
