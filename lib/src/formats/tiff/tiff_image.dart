import 'dart:math' show max, min;
import 'dart:typed_data';

import '../../color/format.dart';
import '../../exif/exif_tag.dart';
import '../../exif/ifd_value.dart';
import '../../image/image.dart';
import '../../image/pixel.dart';
import '../../util/_inflate.dart';
import '../../util/_internal.dart';
import '../../util/bit_utils.dart';
import '../../util/color_util.dart';
import '../../util/float16.dart';
import '../../util/image_exception.dart';
import '../../util/input_buffer.dart';
import '../_guard_decode.dart';
import '../jpeg/jpeg_color_mode.dart';
import '../jpeg/jpeg_data.dart';
import '../jpeg_decoder.dart';
import 'tiff_entry.dart';
import 'tiff_fax_decoder.dart';
import 'tiff_lzw_decoder.dart';

class TiffImage {
  // TIFF tag number for JPEGTables.
  static const _jpegTablesTag = 0x015b;

  Map<int, TiffEntry> tags = {};
  int width = 0;
  int height = 0;
  TiffPhotometricType photometricType = TiffPhotometricType.unknown;
  int compression = 1;
  int bitsPerSample = 1;
  int samplesPerPixel = 1;
  int channelsPerPixel = 1;
  TiffFormat sampleFormat = TiffFormat.uint;
  TiffImageType imageType = TiffImageType.invalid;
  bool isWhiteZero = false;
  int predictor = 1;
  late int chromaSubH;
  late int chromaSubV;
  // YCbCr to RGB conversion: ReferenceBlackWhite and luma coefficients.
  final _yCbCrRef = <double>[0, 255, 128, 255, 128, 255];
  final _yCbCrLuma = <double>[0.299, 0.587, 0.114];
  // Parsed JPEG table segments from the JPEGTables tag, without SOI/EOI.
  Uint8List? _jpegTableData;
  // Indicates if the JPEGTables tag has been read.
  bool _jpegTablesRead = false;
  bool tiled = false;
  int tileWidth = 0;
  int tileHeight = 0;
  List<int>? tileOffsets;
  List<int>? tileByteCounts;
  late int tilesX;
  late int tilesY;
  int? tileSize;
  int? fillOrder = 1;
  int? t4Options = 0;
  int? t6Options = 0;
  int? extraSamples;
  int planarConfiguration = 1;
  int colorMapSamples = 0;
  List<int>? colorMap;
  // Starting index in the [colorMap] for the red channel.
  late int colorMapRed;
  // Starting index in the [colorMap] for the green channel.
  late int colorMapGreen;
  // Starting index in the [colorMap] for the blue channel.
  late int colorMapBlue;

  TiffImage(InputBuffer p) {
    final p3 = InputBuffer.from(p);

    final numDirEntries = p.readUint16();
    directoryBytes = numDirEntries * 12;
    for (var i = 0; i < numDirEntries; ++i) {
      final tag = p.readUint16();
      final ti = p.readUint16();
      final count = p.readUint32();
      if (ti > 13 || ti < 0) {
        // Ignore invalid tag types
        p.skip(4);
        continue;
      }
      final type = IfdValueType.values[ti];
      final typeSize = ifdValueTypeSize[ti];
      var valueOffset = 0;
      // The value for the tag is either stored in another location,
      // or within the tag itself (if the size fits in 4 bytes).
      // We're not reading the data here, just storing offsets.
      if (count * typeSize > 4) {
        valueOffset = p.readUint32();
      } else {
        valueOffset = p.offset;
        p.skip(4);
      }

      final entry = TiffEntry(tag, type, count, p3, valueOffset);

      tags[entry.tag] = entry;
    }

    // Read the values after the entries, so that a tag that is repeated is
    // read once.
    for (final entry in tags.values) {
      final tag = entry.tag;
      if (tag == exifTagNameToID['ImageWidth']) {
        width = entry.read()?.toInt() ?? 0;
      } else if (tag == exifTagNameToID['ImageLength']) {
        height = entry.read()?.toInt() ?? 0;
      } else if (tag == exifTagNameToID['PhotometricInterpretation']) {
        final v = entry.read();
        final pt = v?.toInt() ?? TiffPhotometricType.values.length;
        if (pt < TiffPhotometricType.values.length) {
          photometricType = TiffPhotometricType.values[pt];
        } else {
          photometricType = TiffPhotometricType.unknown;
        }
      } else if (tag == exifTagNameToID['Compression']) {
        compression = entry.read()?.toInt() ?? 0;
      } else if (tag == exifTagNameToID['BitsPerSample']) {
        bitsPerSample = entry.read()?.toInt() ?? 0;
      } else if (tag == exifTagNameToID['SamplesPerPixel']) {
        samplesPerPixel = entry.read()?.toInt() ?? 0;
      } else if (tag == exifTagNameToID['Predictor']) {
        predictor = entry.read()?.toInt() ?? 0;
      } else if (tag == exifTagNameToID['SampleFormat']) {
        final v = entry.read()?.toInt() ?? 0;
        sampleFormat = TiffFormat.values[v];
      } else if (tag == exifTagNameToID['ColorMap']) {
        final v = entry.read();
        if (v != null) {
          colorMap = v.toData().buffer.asUint16List();
          colorMapRed = 0;
          colorMapGreen = colorMap!.length ~/ 3;
          colorMapBlue = colorMapGreen * 2;
        }
      }
    }

    if (colorMap != null && photometricType == TiffPhotometricType.palette) {
      // Only support RGB palettes.
      colorMapSamples = 3;
      samplesPerPixel = 1;
    }

    if (width == 0 || height == 0) {
      return;
    }

    if (colorMap != null && bitsPerSample <= 8) {
      final cm = colorMap!;
      final len = cm.length;
      for (var i = 0; i < len; ++i) {
        cm[i] >>= 8;
      }
    }

    if (photometricType == TiffPhotometricType.whiteIsZero) {
      isWhiteZero = true;
    }

    channelsPerPixel = samplesPerPixel;

    if (hasTag(exifTagNameToID['TileOffsets']!)) {
      tiled = true;
      // Image is in tiled format
      tileWidth = _readTag(exifTagNameToID['TileWidth']!);
      tileHeight = _readTag(exifTagNameToID['TileLength']!);
      tileOffsets = _readTagList(exifTagNameToID['TileOffsets']!);
      tileByteCounts = _readTagList(exifTagNameToID['TileByteCounts']!);
    } else {
      tiled = false;

      tileWidth = _readTag(exifTagNameToID['TileWidth']!, width);
      if (!hasTag(exifTagNameToID['RowsPerStrip']!)) {
        tileHeight = _readTag(exifTagNameToID['TileLength']!, height);
      } else {
        final l = _readTag(exifTagNameToID['RowsPerStrip']!);
        var infinity = 1;
        infinity = (infinity << 32) - 1;
        if (l == infinity) {
          // 2^32 - 1 (effectively infinity, entire image is 1 strip)
          tileHeight = height;
        } else {
          tileHeight = l;
        }
      }
      // The last strip holds the rows that remain.
      if (tileHeight > height) {
        tileHeight = height;
      }

      tileOffsets = _readTagList(exifTagNameToID['StripOffsets']!);
      tileByteCounts = _readTagList(exifTagNameToID['StripByteCounts']!);
    }

    // Calculate number of tiles and the tileSize in bytes
    tilesX = (width + tileWidth - 1) ~/ tileWidth;
    tilesY = (height + tileHeight - 1) ~/ tileHeight;
    tileSize = tileWidth * tileHeight * samplesPerPixel;

    fillOrder = _readTag(exifTagNameToID['FillOrder']!, 1);
    t4Options = _readTag(exifTagNameToID['T4Options']!);
    t6Options = _readTag(exifTagNameToID['T6Options']!);
    extraSamples = _readTag(exifTagNameToID['ExtraSamples']!);
    planarConfiguration = _readTag(exifTagNameToID['PlanarConfiguration']!, 1);

    // Determine which kind of image we are dealing with.
    switch (photometricType) {
      case TiffPhotometricType.whiteIsZero:
      case TiffPhotometricType.blackIsZero:
        if (bitsPerSample == 1 && samplesPerPixel == 1) {
          imageType = TiffImageType.bilevel;
        } else if (bitsPerSample == 4 && samplesPerPixel == 1) {
          imageType = TiffImageType.gray4bit;
        } else if (_isPacked || bitsPerSample % 8 == 0) {
          if (samplesPerPixel == 1) {
            imageType = TiffImageType.gray;
          } else if (samplesPerPixel == 2) {
            imageType = TiffImageType.grayAlpha;
          } else {
            imageType = TiffImageType.generic;
          }
        }
        break;
      case TiffPhotometricType.rgb:
        if (_isPacked || bitsPerSample % 8 == 0) {
          if (samplesPerPixel == 3) {
            imageType = TiffImageType.rgb;
          } else if (samplesPerPixel == 4) {
            imageType = TiffImageType.rgba;
          } else {
            imageType = TiffImageType.generic;
          }
        }
        break;
      case TiffPhotometricType.palette:
        if (samplesPerPixel == 1 &&
            colorMap != null &&
            (_isPacked || bitsPerSample == 8 || bitsPerSample == 16)) {
          imageType = TiffImageType.palette;
        }
        break;
      case TiffPhotometricType.transparencyMask: // Transparency mask
        if (bitsPerSample == 1 && samplesPerPixel == 1) {
          imageType = TiffImageType.bilevel;
        }
        break;
      case TiffPhotometricType.yCbCr:
        chromaSubH = 2;
        chromaSubV = 2;
        final subTag = tags[exifTagNameToID['YCbCrSubSampling']!]?.read();
        if (subTag != null && subTag.length >= 2) {
          chromaSubH = subTag.toInt();
          chromaSubV = subTag.toInt(1);
        }
        final refTag = tags[exifTagNameToID['ReferenceBlackWhite']!]?.read();
        if (refTag != null && refTag.length >= 6) {
          for (var i = 0; i < 6; ++i) {
            _yCbCrRef[i] = refTag.toDouble(i);
          }
        }
        final lumaTag = tags[exifTagNameToID['YCbCrCoefficients']!]?.read();
        if (lumaTag != null && lumaTag.length >= 3) {
          for (var i = 0; i < 3; ++i) {
            _yCbCrLuma[i] = lumaTag.toDouble(i);
          }
        }
        if ((compression == TiffCompression.jpeg ||
                compression == TiffCompression.oldJpeg) &&
            bitsPerSample == 8 &&
            samplesPerPixel == 3) {
          // The JPEG decoder converts to RGB, or for separate planes
          // _decodePlanarJpeg does.
          imageType = TiffImageType.rgb;
        } else {
          final validSub =
              (chromaSubH == 1 || chromaSubH == 2 || chromaSubH == 4) &&
                  (chromaSubV == 1 || chromaSubV == 2 || chromaSubV == 4);
          if (bitsPerSample == 8 && samplesPerPixel == 3 && validSub) {
            imageType = TiffImageType.yCbCrSub;
          } else if (chromaSubH * chromaSubV == 1) {
            imageType = TiffImageType.generic;
          }
        }
        break;
      case TiffPhotometricType.cmyk:
        if (bitsPerSample % 8 == 0) {
          imageType = TiffImageType.generic;
        }
        if (samplesPerPixel == 4) {
          channelsPerPixel = 3;
        } else if (samplesPerPixel == 5) {
          channelsPerPixel = 4;
        }
        break;
      default: // Other including CMYK, CIE L*a*b*, unknown.
        if (bitsPerSample % 8 == 0) {
          imageType = TiffImageType.generic;
        }
        break;
    }
  }

  bool get isValid => width != 0 && height != 0;

  // Whether a byte holds more than one sample.
  bool get _isPacked =>
      bitsPerSample == 1 || bitsPerSample == 2 || bitsPerSample == 4;

  /// Decodes this page from [p] using its TIFF tags, including sample format,
  /// bit depth and strip or tile layout.
  Image decode(InputBuffer p) {
    // Rows without any bytes would make decoding loop forever.
    if (samplesPerPixel < 1 || bitsPerSample < 1) {
      throw ImageException('Invalid TIFF with $samplesPerPixel samples of '
          '$bitsPerSample bits');
    }

    final isFloat = sampleFormat == TiffFormat.float;
    final isInt = sampleFormat == TiffFormat.int;
    final format = bitsPerSample == 1
        ? Format.uint1
        : bitsPerSample == 2
            ? Format.uint2
            : bitsPerSample == 4
                ? Format.uint4
                : isFloat && bitsPerSample == 16
                    ? Format.float16
                    : isFloat && bitsPerSample == 32
                        ? Format.float32
                        : isFloat && bitsPerSample == 64
                            ? Format.float64
                            : isInt && bitsPerSample == 8
                                ? Format.int8
                                : isInt && bitsPerSample == 16
                                    ? Format.int16
                                    : isInt && bitsPerSample == 32
                                        ? Format.int32
                                        : bitsPerSample == 16
                                            ? Format.uint16
                                            : bitsPerSample == 32
                                                ? Format.uint32
                                                : Format.uint8;
    final hasPalette =
        colorMap != null && photometricType == TiffPhotometricType.palette;
    final numChannels = hasPalette ? 3 : channelsPerPixel;

    final image = Image(
        width: width,
        height: height,
        format: format,
        numChannels: numChannels,
        withPalette: hasPalette,
        // Colors are 16 bits in the file, and scaled to 8 for smaller indices.
        paletteFormat: _isPacked ? Format.uint8 : format);

    if (hasPalette) {
      final p = image.palette!;
      final cm = colorMap!;
      const numChannels = 3; // Only support RGB palettes
      final numColors = min(cm.length ~/ numChannels, p.numColors);
      var ri = colorMapRed;
      var gi = colorMapGreen;
      var bi = colorMapBlue;
      final colorMapSize = cm.length;
      for (var i = 0; i < numColors; ++i, ++ri, ++gi, ++bi) {
        if (bi >= colorMapSize) {
          break;
        }
        p.setRgb(i, cm[ri], cm[gi], cm[bi]);
      }
    }

    if (compression == TiffCompression.oldJpeg) {
      final stream = _oldJpegStream(p);
      if (stream != null) {
        final jpeg =
            JpegDecoder(maxPixels: width * height, fancyUpsampling: false)
                .decode(stream);
        if (jpeg != null) {
          _jpegToImage(jpeg, image, 0, 0, min(width, jpeg.width),
              min(height, jpeg.height));
        }
        return image;
      }
    }

    if (planarConfiguration == 2 && compression == TiffCompression.jpeg) {
      _decodePlanarJpeg(p, image);
      return image;
    }

    for (var tileY = 0, ti = 0; tileY < tilesY; ++tileY) {
      for (var tileX = 0; tileX < tilesX; ++tileX, ++ti) {
        _decodeTile(p, image, tileX, tileY);
      }
    }

    return image;
  }

  // Old-style JPEG (TIFF Technical Note #2) can keep the JPEG header at
  // JPEGInterchangeFormat and split one scan across the strips, the first
  // strip starting with the SOS marker. Joins them into one JPEG stream, with
  // a restart marker between strips as libtiff does. Returns null when the
  // file isn't laid out that way.
  Uint8List? _oldJpegStream(InputBuffer p) {
    final headerOffset = _readTag(exifTagNameToID['JPEGInterchangeFormat']!);
    final headerLength =
        _readTag(exifTagNameToID['JPEGInterchangeFormatLength']!);
    final offsets = tileOffsets;
    final counts = tileByteCounts;
    final bytes = p.buffer;
    if (tiled ||
        headerOffset <= 0 ||
        headerLength < 4 ||
        headerOffset + headerLength > bytes.length ||
        offsets == null ||
        counts == null ||
        offsets.isEmpty ||
        counts.length < offsets.length) {
      return null;
    }

    final headerEnd = headerOffset + headerLength;
    if (bytes[headerOffset] != 0xff || bytes[headerOffset + 1] != 0xd8) {
      return null;
    }

    // Walk the header's segments for the sampling factors and any DRI.
    var pos = headerOffset + 2;
    var hMax = 1;
    var vMax = 1;
    var hasDri = false;
    while (pos + 4 <= headerEnd && bytes[pos] == 0xff) {
      final marker = bytes[pos + 1];
      if (marker == 0xd9) {
        break;
      }
      if (marker == 0xda) {
        // The header holds a whole JPEG.
        return Uint8List.fromList(bytes.sublist(headerOffset, headerEnd));
      }
      final length = (bytes[pos + 2] << 8) | bytes[pos + 3];
      if (length < 2 || pos + 2 + length > headerEnd) {
        return null;
      }
      if (marker == 0xdd) {
        hasDri = true;
      } else if (marker >= 0xc0 && marker <= 0xc2 && length >= 8) {
        final numComponents = bytes[pos + 9];
        for (var i = 0; i < numComponents; ++i) {
          final c = pos + 10 + i * 3;
          if (c + 2 >= pos + 2 + length) {
            break;
          }
          hMax = max(hMax, bytes[c + 1] >> 4);
          vMax = max(vMax, bytes[c + 1] & 0xf);
        }
      }
      pos += 2 + length;
    }

    final numStrips = offsets.length;
    for (var i = 0; i < numStrips; ++i) {
      if (offsets[i] + counts[i] > bytes.length || counts[i] < 2) {
        return null;
      }
    }
    if (bytes[offsets[0]] != 0xff || bytes[offsets[0] + 1] != 0xda) {
      return null;
    }

    // Each strip is coded on its own, so the scan restarts between strips.
    var restartInterval = 0;
    if (numStrips > 1 && !hasDri) {
      final mcuWidth = 8 * hMax;
      final mcuHeight = 8 * vMax;
      if (tileHeight % mcuHeight != 0) {
        return null;
      }
      restartInterval =
          ((width + mcuWidth - 1) ~/ mcuWidth) * (tileHeight ~/ mcuHeight);
      if (restartInterval == 0 || restartInterval > 0xffff) {
        return null;
      }
    }

    final out = BytesBuilder(copy: false)
      ..add(bytes.sublist(headerOffset, pos));
    if (restartInterval != 0) {
      out.add([0xff, 0xdd, 0, 4, restartInterval >> 8, restartInterval & 0xff]);
    }
    for (var i = 0; i < numStrips; ++i) {
      if (i > 0 && restartInterval != 0) {
        out.add([0xff, 0xd0 + ((i - 1) & 7)]);
      }
      out.add(bytes.sublist(offsets[i], offsets[i] + counts[i]));
    }
    out.add([0xff, 0xd9]);
    return out.takeBytes();
  }

  /// The number of bytes of the entries of the directory.
  @internal
  int directoryBytes = 0;

  /// The number of bytes of the tag values that have been read.
  @internal
  int get valueBytes => tags.values
      .fold(0, (n, e) => e.value == null ? n : n + e.count * e.typeSize);

  /// The number of bytes of the offsets and sizes of the tiles.
  @internal
  int get tileListBytes =>
      ['TileOffsets', 'TileByteCounts', 'StripOffsets', 'StripByteCounts']
          .map((name) => tags[exifTagNameToID[name]])
          .fold(0, (n, e) => e?.value == null ? n : n + e!.count * e.typeSize);

  /// The number of compressed bytes that decoding all the tiles reads, from a
  /// file of [fileLength] bytes.
  @internal
  int compressedLength(int fileLength) {
    final counts = tileByteCounts;
    if (counts == null || compression == TiffCompression.none) {
      return 0;
    }
    var length = 0;
    if (compression == TiffCompression.jpeg) {
      // Each tile reads the tables again.
      final tables = tags[_jpegTablesTag];
      if (tables != null) {
        // Tables that are smaller than a tile are limited by the pixels.
        final size = tables.count * tables.typeSize;
        length = max(size - tileWidth * tileHeight, 0) * max(counts.length, 1);
      }
    } else if (compression == TiffCompression.oldJpeg) {
      // The header, or a whole JPEG, isn't in the strips.
      length = _readTag(exifTagNameToID['JPEGInterchangeFormatLength']!)
          .clamp(0, fileLength);
    }
    for (final count in counts) {
      length += count <= 0 && _isFax ? fileLength : count.clamp(0, fileLength);
    }
    return length;
  }

  bool get _isFax =>
      compression == TiffCompression.ccittRle ||
      compression == TiffCompression.ccittFax3 ||
      compression == TiffCompression.ccittFax4;

  /// Whether this page contains the numeric TIFF [tag].
  bool hasTag(int tag) => tags.containsKey(tag);

  void _decodeTile(InputBuffer p, Image image, int tileX, int tileY) {
    // Read the data, uncompressing as needed. Samples smaller than a byte are
    // packed together. Separate planes of them aren't supported.
    if (_isPacked &&
        imageType != TiffImageType.invalid &&
        (samplesPerPixel == 1 || planarConfiguration == 1)) {
      _decodePackedTile(p, image, tileX, tileY);
      return;
    }
    if (imageType == TiffImageType.yCbCrSub) {
      _decodeYCbCrSubTile(p, image, tileX, tileY);
      return;
    }

    final tileIndex = tileY * tilesX + tileX;
    p.offset = tileOffsets![tileIndex];

    final outX = tileX * tileWidth;
    final outY = tileY * tileHeight;

    final byteCount = tileByteCounts![tileIndex];
    final rows = _rowsInTile(outY);
    final sampleBytes = (bitsPerSample + 7) >> 3;
    final bytesInThisTile = tileWidth * rows * samplesPerPixel * sampleBytes;

    InputBuffer byteData;
    if (bitsPerSample == 8 ||
        bitsPerSample == 16 ||
        bitsPerSample == 32 ||
        bitsPerSample == 64) {
      if (compression == TiffCompression.none) {
        byteData = p;
      } else if (compression == TiffCompression.lzw) {
        byteData =
            InputBuffer(Uint8List(bytesInThisTile), bigEndian: p.bigEndian);
        final decoder = LzwDecoder();
        try {
          decoder.decode(
              InputBuffer.from(p, length: byteCount), byteData.buffer);
        } catch (e) {
          //print(e);
        }
        _undoPredictor(byteData);
      } else if (compression == TiffCompression.packBits) {
        byteData =
            InputBuffer(Uint8List(bytesInThisTile), bigEndian: p.bigEndian);
        _decodePackBits(InputBuffer.from(p, length: byteCount), bytesInThisTile,
            byteData.buffer);
      } else if (compression == TiffCompression.deflate ||
          compression == TiffCompression.zip) {
        final data = p.toList(0, byteCount);
        byteData =
            InputBuffer(inflate(data, bytesInThisTile), bigEndian: p.bigEndian);
        _undoPredictor(byteData);
      } else if (compression == TiffCompression.oldJpeg ||
          compression == TiffCompression.jpeg) {
        final tile = _decodeJpegTile(p, byteCount);
        if (tile != null) {
          _jpegToImage(tile, image, outX, outY, tileWidth, tileHeight);
        }
        return;
      } else {
        throw ImageException('Unsupported Compression Type: $compression');
      }

      final rgb = [0, 0, 0];

      final dataStart = byteData.offset;
      final rowBytes = tileWidth * samplesPerPixel * sampleBytes;
      for (var y = 0, py = outY; y < tileHeight && py < height; ++y, ++py) {
        // The previous row can end with pixels outside of the image.
        byteData.offset = dataStart + y * rowBytes;
        for (var x = 0, px = outX; x < tileWidth; ++x, ++px) {
          if (byteData.isEOS || px >= width || py >= height) {
            break;
          }
          if (samplesPerPixel == 1) {
            if (sampleFormat == TiffFormat.float) {
              num sample = 0;
              if (bitsPerSample == 32) {
                sample = byteData.readFloat32();
              } else if (bitsPerSample == 64) {
                sample = byteData.readFloat64();
              } else if (bitsPerSample == 16) {
                sample = Float16.float16ToDouble(byteData.readUint16());
              }
              if (px < width && py < height) {
                image.setPixelR(px, py, sample);
              }
            } else {
              var sample = 0;
              if (bitsPerSample == 8) {
                sample = sampleFormat == TiffFormat.int
                    ? byteData.readInt8()
                    : byteData.readByte();
              } else if (bitsPerSample == 16) {
                sample = sampleFormat == TiffFormat.int
                    ? byteData.readInt16()
                    : byteData.readUint16();
              } else if (bitsPerSample == 32) {
                sample = sampleFormat == TiffFormat.int
                    ? byteData.readInt32()
                    : byteData.readUint32();
              }

              if (photometricType == TiffPhotometricType.whiteIsZero) {
                final mx = image.maxChannelValue as int;
                sample = mx - sample;
              }

              if (px < width && py < height) {
                image.setPixelR(px, py, sample);
              }
            }
          } else if (samplesPerPixel == 2) {
            var gray = 0;
            var alpha = 0;
            if (bitsPerSample == 8) {
              gray = sampleFormat == TiffFormat.int
                  ? byteData.readInt8()
                  : byteData.readByte();
              alpha = sampleFormat == TiffFormat.int
                  ? byteData.readInt8()
                  : byteData.readByte();
            } else if (bitsPerSample == 16) {
              gray = sampleFormat == TiffFormat.int
                  ? byteData.readInt16()
                  : byteData.readUint16();
              alpha = sampleFormat == TiffFormat.int
                  ? byteData.readInt16()
                  : byteData.readUint16();
            } else if (bitsPerSample == 32) {
              gray = sampleFormat == TiffFormat.int
                  ? byteData.readInt32()
                  : byteData.readUint32();
              alpha = sampleFormat == TiffFormat.int
                  ? byteData.readInt32()
                  : byteData.readUint32();
            }

            if (px < width && py < height) {
              // A 2 channel image is grayscale+alpha.
              image.setPixelRgba(px, py, gray, 0, 0, alpha);
            }
          } else if (samplesPerPixel == 3) {
            if (sampleFormat == TiffFormat.float) {
              var r = 0.0;
              var g = 0.0;
              var b = 0.0;
              if (bitsPerSample == 32) {
                r = byteData.readFloat32();
                g = byteData.readFloat32();
                b = byteData.readFloat32();
              } else if (bitsPerSample == 64) {
                r = byteData.readFloat64();
                g = byteData.readFloat64();
                b = byteData.readFloat64();
              } else if (bitsPerSample == 16) {
                r = Float16.float16ToDouble(byteData.readUint16());
                g = Float16.float16ToDouble(byteData.readUint16());
                b = Float16.float16ToDouble(byteData.readUint16());
              }
              if (px < width && py < height) {
                image.setPixelRgb(px, py, r, g, b);
              }
            } else {
              var r = 0;
              var g = 0;
              var b = 0;
              if (bitsPerSample == 8) {
                r = sampleFormat == TiffFormat.int
                    ? byteData.readInt8()
                    : byteData.readByte();
                g = sampleFormat == TiffFormat.int
                    ? byteData.readInt8()
                    : byteData.readByte();
                b = sampleFormat == TiffFormat.int
                    ? byteData.readInt8()
                    : byteData.readByte();
              } else if (bitsPerSample == 16) {
                r = sampleFormat == TiffFormat.int
                    ? byteData.readInt16()
                    : byteData.readUint16();
                g = sampleFormat == TiffFormat.int
                    ? byteData.readInt16()
                    : byteData.readUint16();
                b = sampleFormat == TiffFormat.int
                    ? byteData.readInt16()
                    : byteData.readUint16();
              } else if (bitsPerSample == 32) {
                r = sampleFormat == TiffFormat.int
                    ? byteData.readInt32()
                    : byteData.readUint32();
                g = sampleFormat == TiffFormat.int
                    ? byteData.readInt32()
                    : byteData.readUint32();
                b = sampleFormat == TiffFormat.int
                    ? byteData.readInt32()
                    : byteData.readUint32();
              }

              if (px < width && py < height) {
                image.setPixelRgb(px, py, r, g, b);
              }
            }
          } else if (samplesPerPixel >= 4) {
            if (sampleFormat == TiffFormat.float) {
              var r = 0.0;
              var g = 0.0;
              var b = 0.0;
              var a = 0.0;
              if (bitsPerSample == 32) {
                r = byteData.readFloat32();
                g = byteData.readFloat32();
                b = byteData.readFloat32();
                a = byteData.readFloat32();
              } else if (bitsPerSample == 64) {
                r = byteData.readFloat64();
                g = byteData.readFloat64();
                b = byteData.readFloat64();
                a = byteData.readFloat64();
              } else if (bitsPerSample == 16) {
                r = Float16.float16ToDouble(byteData.readUint16());
                g = Float16.float16ToDouble(byteData.readUint16());
                b = Float16.float16ToDouble(byteData.readUint16());
                a = Float16.float16ToDouble(byteData.readUint16());
              }
              if (px < width && py < height) {
                image.setPixelRgba(px, py, r, g, b, a);
              }
            } else {
              var r = 0;
              var g = 0;
              var b = 0;
              var a = 0;
              var alpha = image.maxChannelValue as int;
              if (bitsPerSample == 8) {
                r = sampleFormat == TiffFormat.int
                    ? byteData.readInt8()
                    : byteData.readByte();
                g = sampleFormat == TiffFormat.int
                    ? byteData.readInt8()
                    : byteData.readByte();
                b = sampleFormat == TiffFormat.int
                    ? byteData.readInt8()
                    : byteData.readByte();
                a = sampleFormat == TiffFormat.int
                    ? byteData.readInt8()
                    : byteData.readByte();
                if (samplesPerPixel == 5) {
                  alpha = sampleFormat == TiffFormat.int
                      ? byteData.readInt8()
                      : byteData.readByte();
                }
              } else if (bitsPerSample == 16) {
                r = sampleFormat == TiffFormat.int
                    ? byteData.readInt16()
                    : byteData.readUint16();
                g = sampleFormat == TiffFormat.int
                    ? byteData.readInt16()
                    : byteData.readUint16();
                b = sampleFormat == TiffFormat.int
                    ? byteData.readInt16()
                    : byteData.readUint16();
                a = sampleFormat == TiffFormat.int
                    ? byteData.readInt16()
                    : byteData.readUint16();
                if (samplesPerPixel == 5) {
                  alpha = sampleFormat == TiffFormat.int
                      ? byteData.readInt16()
                      : byteData.readUint16();
                }
              } else if (bitsPerSample == 32) {
                r = sampleFormat == TiffFormat.int
                    ? byteData.readInt32()
                    : byteData.readUint32();
                g = sampleFormat == TiffFormat.int
                    ? byteData.readInt32()
                    : byteData.readUint32();
                b = sampleFormat == TiffFormat.int
                    ? byteData.readInt32()
                    : byteData.readUint32();
                a = sampleFormat == TiffFormat.int
                    ? byteData.readInt32()
                    : byteData.readUint32();
                if (samplesPerPixel == 5) {
                  alpha = sampleFormat == TiffFormat.int
                      ? byteData.readInt32()
                      : byteData.readUint32();
                }
              }

              if (photometricType == TiffPhotometricType.cmyk) {
                cmykToRgb(r, g, b, a, rgb);
                r = rgb[0];
                g = rgb[1];
                b = rgb[2];
                a = alpha;
              }

              if (px < width && py < height) {
                image.setPixelRgba(px, py, r, g, b, a);
              }
            }
          }
        }
      }
    } else {
      throw ImageException('Unsupported bitsPerSample: $bitsPerSample');
    }
  }

  void _jpegToImage(Image tile, Image image, int outX, int outY, int tileWidth,
      int tileHeight) {
    final width = min(tileWidth, min(tile.width, image.width - outX));
    final height = min(tileHeight, min(tile.height, image.height - outY));
    if (width <= 0 || height <= 0) {
      return;
    }
    final invert = photometricType == TiffPhotometricType.whiteIsZero;
    final mx = image.maxChannelValue.toInt();
    final channels = image.numChannels;
    final p = tile.getPixel(0, 0);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        tile.getPixel(x, y, p);
        var r = p.r;
        var g = p.g;
        var b = p.b;
        if (invert) {
          r = mx - r;
          if (channels >= 3) {
            g = mx - g;
            b = mx - b;
          }
        }
        if (channels == 1) {
          image.setPixelR(x + outX, y + outY, r);
        } else if (channels == 2) {
          image.setPixelRgba(x + outX, y + outY, r, 0, 0, p.a);
        } else if (channels == 3) {
          image.setPixelRgb(x + outX, y + outY, r, g, b);
        } else {
          image.setPixelRgba(x + outX, y + outY, r, g, b, p.a);
        }
      }
    }
  }

  // The color space of the JPEG samples as the TIFF declares it. libtiff
  // decodes the samples as they're stored, converting only YCbCr, rather
  // than going by the JPEG's markers. Old-style JPEG keeps guessing from the
  // markers, as its streams often don't match the photometric.
  JpegColorMode? _jpegColorMode() {
    if (compression != TiffCompression.jpeg) {
      return null;
    }
    if (planarConfiguration == 2) {
      return JpegColorMode.grayscale;
    }
    switch (photometricType) {
      case TiffPhotometricType.whiteIsZero:
      case TiffPhotometricType.blackIsZero:
        return samplesPerPixel == 1
            ? JpegColorMode.grayscale
            : samplesPerPixel == 2
                ? JpegColorMode.grayscaleAlpha
                : null;
      case TiffPhotometricType.rgb:
        return samplesPerPixel == 3
            ? JpegColorMode.rgb
            : samplesPerPixel == 4
                ? JpegColorMode.rgba
                : null;
      case TiffPhotometricType.yCbCr:
        return samplesPerPixel == 3 ? JpegColorMode.yCbCr : null;
      case TiffPhotometricType.cmyk:
        return samplesPerPixel == 4 ? JpegColorMode.cmyk : null;
      default:
        return null;
    }
  }

  // Decodes a JPEG strip or tile from the current input buffer offset.
  Image? _decodeJpegTile(InputBuffer p, int byteCount) {
    var data = p.toUint8List(0, byteCount);
    if (compression == TiffCompression.jpeg) {
      data = _jpegStream(data);
    }
    // Old-style JPEG keeps box upsampling for compatibility.
    final fancyUpsampling = compression != TiffCompression.oldJpeg;
    final colorMode = _jpegColorMode();
    return guardDecode(() => (JpegData()
          ..maxPixels = tileWidth * tileHeight
          ..fancyUpsampling = fancyUpsampling
          ..declaredColorMode = colorMode)
        .decodeImage(data));
  }

  // Decodes planar-separated JPEG strips or tiles, where each component plane
  // is encoded independently as a single-component JPEG stream. The chroma
  // planes of YCbCr images are subsampled.
  void _decodePlanarJpeg(InputBuffer p, Image image) {
    final offsets = tileOffsets;
    final counts = tileByteCounts;
    if (offsets == null || counts == null) {
      throw ImageException('Missing planar JPEG tile offsets');
    }
    final tilesPerPlane = tilesX * tilesY;
    final isCmyk =
        photometricType == TiffPhotometricType.cmyk && samplesPerPixel == 4;
    final isYCbCr = photometricType == TiffPhotometricType.yCbCr &&
        samplesPerPixel == 3 &&
        image.format == Format.uint8 &&
        image.numChannels == 3;
    final isDirect = !isCmyk &&
        image.format == Format.uint8 &&
        image.numChannels == samplesPerPixel &&
        (photometricType == TiffPhotometricType.rgb ||
            photometricType == TiffPhotometricType.blackIsZero ||
            photometricType == TiffPhotometricType.whiteIsZero);
    if (!isCmyk && !isYCbCr && !isDirect) {
      throw ImageException('Unsupported planar JPEG: photometric '
          '${photometricType.name}, $samplesPerPixel samples');
    }
    final subH = isYCbCr ? chromaSubH : 1;
    final subV = isYCbCr ? chromaSubV : 1;
    if (!_validChromaSub(subH) || !_validChromaSub(subV)) {
      throw ImageException('Invalid YCbCrSubSampling: $subH x $subV');
    }

    final planes = <Uint8List>[];
    final target = isDirect ? image.data!.toUint8List() : null;
    final destChannels = isDirect ? image.numChannels : 1;
    final invertWhite = photometricType == TiffPhotometricType.whiteIsZero;
    for (var plane = 0; plane < samplesPerPixel; ++plane) {
      // The size of a sample of this plane in pixels.
      final sh = plane > 0 ? subH : 1;
      final sv = plane > 0 ? subV : 1;
      final planeWidth = (width + sh - 1) ~/ sh;
      final planeHeight = (height + sv - 1) ~/ sv;
      final planeTileWidth = (tileWidth + sh - 1) ~/ sh;
      final planeTileHeight = (tileHeight + sv - 1) ~/ sv;
      final dest = target ?? Uint8List(planeWidth * planeHeight);
      if (!isDirect) {
        planes.add(dest);
      }
      final destStride = isDirect ? image.data!.rowStride : planeWidth;
      final destChannel = isDirect ? plane : 0;
      for (var tileY = 0, ti = 0; tileY < tilesY; ++tileY) {
        for (var tileX = 0; tileX < tilesX; ++tileX, ++ti) {
          final tileIndex = plane * tilesPerPlane + ti;
          if (tileIndex >= offsets.length || tileIndex >= counts.length) {
            throw ImageException('Invalid planar JPEG tile: $tileIndex');
          }
          final offset = offsets[tileIndex];
          final count = counts[tileIndex];
          p.offset = offset;
          final tile = _decodeJpegTile(p, count);
          if (tile == null) {
            continue;
          }
          final outX = tileX * tileWidth ~/ sh;
          final outY = tileY * tileHeight ~/ sv;
          final copyW = min(tile.width, min(planeTileWidth, planeWidth - outX));
          final copyH =
              min(tile.height, min(planeTileHeight, planeHeight - outY));
          final tileData = tile.data!.toUint8List();
          final tileStride = tile.data!.rowStride;
          final tileChannels = tile.numChannels;
          final invert = invertWhite && plane == 0;
          for (var y = 0; y < copyH; ++y) {
            var si = y * tileStride;
            var di =
                (outY + y) * destStride + outX * destChannels + destChannel;
            for (var x = 0; x < copyW; ++x, si += tileChannels) {
              var v = tileData[si];
              if (invert) {
                v = 255 - v;
              }
              dest[di] = v;
              di += destChannels;
            }
          }
        }
      }
    }

    if (isCmyk) {
      final c = planes[0];
      final m = planes[1];
      final y = planes[2];
      final k = planes[3];
      final rgb = <int>[0, 0, 0];
      for (var py = 0; py < height; ++py) {
        var di = py * width;
        for (var px = 0; px < width; ++px, ++di) {
          cmykToRgb(c[di], m[di], y[di], k[di], rgb);
          image.setPixelRgb(px, py, rgb[0], rgb[1], rgb[2]);
        }
      }
    } else if (isYCbCr) {
      final lum = planes[0];
      final cbPlane = planes[1];
      final crPlane = planes[2];
      final chromaWidth = (width + subH - 1) ~/ subH;
      final yc = _YCbCrToRgb(_yCbCrRef, _yCbCrLuma);
      final out = image.data!.toUint8List();
      final stride = image.data!.rowStride;
      for (var py = 0; py < height; ++py) {
        final chromaRow = (py ~/ subV) * chromaWidth;
        var li = py * width;
        var di = py * stride;
        for (var px = 0; px < width; ++px, ++li, di += 3) {
          final ci = chromaRow + px ~/ subH;
          final cb = (cbPlane[ci] - yc.cbBlack) * yc.cbScale;
          final cr = (crPlane[ci] - yc.crBlack) * yc.crScale;
          final l = (lum[li] - yc.yBlack) * yc.yScale;
          out[di] = (l + yc.crToR * cr).round().clamp(0, 255);
          out[di + 1] =
              (l - yc.cbToG * cb - yc.crToG * cr).round().clamp(0, 255);
          out[di + 2] = (l + yc.cbToB * cb).round().clamp(0, 255);
        }
      }
    }
  }

  static bool _validChromaSub(int s) => s == 1 || s == 2 || s == 4;

  // Gets the parsed JPEG table segments from the JPEGTables tag.
  Uint8List? _getJpegTableData() {
    if (!_jpegTablesRead) {
      _jpegTablesRead = true;
      final entry = tags[_jpegTablesTag];
      if (entry != null) {
        final tables = entry.read()?.toData();
        if (tables != null) {
          _jpegTableData = _parseJpegTables(tables);
        }
      }
    }
    return _jpegTableData;
  }

  // Parses a JPEGTables stream (SOI, table segments, EOI). If the stream ends
  // without an EOI, or with a damaged segment, the segments before it are
  // used.
  static Uint8List? _parseJpegTables(Uint8List tables) {
    if (tables.length < 4 || tables[0] != 0xff || tables[1] != 0xd8) {
      return null;
    }

    var pos = 2;
    while (pos + 1 < tables.length) {
      if (tables[pos] != 0xff) {
        break;
      }
      final markerStart = pos;
      var markerPos = pos + 1;
      while (markerPos < tables.length && tables[markerPos] == 0xff) {
        markerPos++;
      }
      if (markerPos >= tables.length) {
        break;
      }
      final marker = tables[markerPos];
      if (marker == 0xd9) {
        break;
      }
      if (marker == 0x01 || (marker >= 0xd0 && marker <= 0xd7)) {
        pos = markerPos + 1;
        continue;
      }
      if (markerPos + 2 >= tables.length) {
        pos = markerStart;
        break;
      }
      final length = (tables[markerPos + 1] << 8) | tables[markerPos + 2];
      if (length < 2 || markerPos + 1 + length > tables.length) {
        pos = markerStart;
        break;
      }
      pos = markerPos + 1 + length;
    }
    return pos > 2 ? Uint8List.sublistView(tables, 2, pos) : null;
  }

  // Builds a complete JPEG stream for a TIFF JPEG strip or tile. New-style
  // TIFF JPEG stores the DQT/DHT segments in JPEGTables (a standalone
  // SOI..EOI stream), while each strip or tile is another SOI..EOI stream
  // that may omit those tables. The table segments are inserted between the
  // strip's SOI and its remaining markers.
  Uint8List _jpegStream(Uint8List data) {
    final tableData = _getJpegTableData();
    if (tableData == null) {
      return data;
    }

    var start = 0;
    if (data.length >= 2 && data[0] == 0xff && data[1] == 0xd8) {
      start = 2;
    }
    final hasEoi = data.length >= 2 &&
        data[data.length - 2] == 0xff &&
        data[data.length - 1] == 0xd9;
    final bodyLength = data.length - start;
    final out = Uint8List(2 + tableData.length + bodyLength + (hasEoi ? 0 : 2));
    var offset = 0;
    out[offset++] = 0xff;
    out[offset++] = 0xd8;
    out.setRange(offset, offset + tableData.length, tableData);
    offset += tableData.length;
    out.setRange(offset, offset + bodyLength, data, start);
    offset += bodyLength;
    if (!hasEoi) {
      out[offset++] = 0xff;
      out[offset] = 0xd9;
    }
    return out;
  }

  // Restores the samples of a tile or strip from their differences to the pixel
  // on their left, as LZW and Deflate data can store them.
  void _undoPredictor(InputBuffer data) {
    if (predictor != 2 && predictor != 3) {
      return;
    }
    final bytes = data.buffer;
    final sampleBytes = bitsPerSample >> 3;
    final rowSamples = tileWidth * samplesPerPixel;
    final rowBytes = rowSamples * sampleBytes;
    // The floating point predictor differences bytes, which it first groups
    // by their place in the sample, from the highest.
    final isFloat = predictor == 3;
    final size = isFloat ? 1 : sampleBytes;
    final stride = samplesPerPixel * size;
    final low = data.bigEndian ? size - 1 : 0;
    final next = data.bigEndian ? -1 : 1;
    final grouped = isFloat ? Uint8List(rowBytes) : null;

    for (var row = 0; row + rowBytes <= bytes.length; row += rowBytes) {
      for (var i = row + stride; i < row + rowBytes; i += size) {
        var carry = 0;
        for (var b = 0, j = i + low; b < size; ++b, j += next) {
          carry += bytes[j] + bytes[j - stride];
          bytes[j] = carry & 0xff;
          carry >>= 8;
        }
      }
      if (grouped != null) {
        grouped.setRange(0, rowBytes, bytes, row);
        for (var b = 0; b < sampleBytes; ++b) {
          final place = data.bigEndian ? b : sampleBytes - 1 - b;
          for (var i = 0; i < rowSamples; ++i) {
            bytes[row + i * sampleBytes + place] = grouped[b * rowSamples + i];
          }
        }
      }
    }
  }

  // Decode a tile or strip with 1, 2 or 4 bits per sample.
  void _decodePackedTile(InputBuffer p, Image image, int tileX, int tileY) {
    final tileIndex = tileY * tilesX + tileX;
    p.offset = tileOffsets![tileIndex];

    final outX = tileX * tileWidth;
    final outY = tileY * tileHeight;

    final byteCount = tileByteCounts![tileIndex];

    final rows = _rowsInTile(outY);
    final rowBytes = (tileWidth * samplesPerPixel * bitsPerSample + 7) >> 3;
    final size = rowBytes * rows;

    if (_isFax && (bitsPerSample != 1 || samplesPerPixel != 1)) {
      throw ImageException('Fax compression needs 1 bit per pixel');
    }

    // The fax decoder reads up to the end of its buffer, so it also decodes
    // data with a byte count of 0.
    var faxData = p;
    if (_isFax && byteCount > 0) {
      final data = InputBuffer.from(p, length: byteCount);
      faxData = InputBuffer(data.isEOS ? Uint8List(0) : data.toUint8List());
    }

    InputBuffer byteData;
    if (compression == TiffCompression.packBits) {
      byteData = InputBuffer(Uint8List(size));
      _decodePackBits(
          InputBuffer.from(p, length: byteCount), size, byteData.buffer);
    } else if (compression == TiffCompression.lzw) {
      byteData = InputBuffer(Uint8List(size));
      try {
        LzwDecoder()
            .decode(InputBuffer.from(p, length: byteCount), byteData.buffer);
      } catch (_) {}
    } else if (compression == TiffCompression.ccittRle) {
      byteData = InputBuffer(Uint8List(tileWidth * tileHeight));
      try {
        TiffFaxDecoder(fillOrder, tileWidth, tileHeight)
            .decode1D(byteData, faxData, 0, tileHeight);
      } catch (_) {}
    } else if (compression == TiffCompression.ccittFax3) {
      byteData = InputBuffer(Uint8List(tileWidth * tileHeight));
      try {
        TiffFaxDecoder(fillOrder, tileWidth, tileHeight)
            .decode2D(byteData, faxData, 0, tileHeight, t4Options!);
      } catch (_) {}
    } else if (compression == TiffCompression.ccittFax4) {
      byteData = InputBuffer(Uint8List(tileWidth * tileHeight));
      try {
        TiffFaxDecoder(fillOrder, tileWidth, tileHeight)
            .decodeT6(byteData, faxData, 0, tileHeight, t6Options!);
      } catch (_) {}
    } else if (compression == TiffCompression.zip ||
        compression == TiffCompression.deflate) {
      byteData = InputBuffer(inflate(p.toList(0, byteCount), size));
    } else if (compression == TiffCompression.none) {
      byteData = p;
    } else {
      throw ImageException('Unsupported Compression Type: $compression');
    }

    // Each row starts at a byte, with the first pixel in the high bits.
    final bits = bitsPerSample;
    final mask = (1 << bits) - 1;
    final numSamples = min(samplesPerPixel, image.numChannels);
    final endX = min(tileWidth, image.width - outX);
    final endY = min(rows, image.height - outY);
    Pixel? pixel;
    for (var y = 0; y < endY; ++y) {
      final row = y * rowBytes;
      for (var x = 0; x < endX; ++x) {
        final dst = pixel = image.getPixel(outX + x, outY + y, pixel);
        for (var c = 0; c < numSamples; ++c) {
          final bit = (x * samplesPerPixel + c) * bits;
          final index = row + (bit >> 3);
          if (index >= byteData.length) {
            return;
          }
          var v = (byteData[index] >> (8 - bits - (bit & 7))) & mask;
          if (isWhiteZero && c == 0) {
            v = mask - v;
          }
          if (image.hasPalette) {
            dst.index = v;
          } else {
            dst[c] = v;
          }
        }
      }
    }
  }

  // The number of rows stored in the tile or strip starting at row [outY].
  // Tiles are always full size, but the last strip holds only the rows left.
  int _rowsInTile(int outY) =>
      tiled ? tileHeight : min(tileHeight, height - outY);

  // Decode a tile or strip of 8-bit YCbCr data, stored as data units of
  // chromaSubH x chromaSubV luma samples followed by one Cb and one Cr.
  void _decodeYCbCrSubTile(InputBuffer p, Image image, int tileX, int tileY) {
    final tileIndex = tileY * tilesX + tileX;
    p.offset = tileOffsets![tileIndex];
    final src = InputBuffer.from(p, length: tileByteCounts![tileIndex]);

    final outX = tileX * tileWidth;
    final outY = tileY * tileHeight;
    final subH = chromaSubH;
    final subV = chromaSubV;
    final blocksX = (tileWidth + subH - 1) ~/ subH;
    final blocksY = (_rowsInTile(outY) + subV - 1) ~/ subV;
    final unitSize = subH * subV + 2;
    final size = blocksX * blocksY * unitSize;

    List<int> data;
    if (compression == TiffCompression.none) {
      data = src.toUint8List(0, min(size, src.length));
    } else if (compression == TiffCompression.lzw) {
      data = Uint8List(size);
      try {
        LzwDecoder().decode(src, data);
      } catch (_) {}
    } else if (compression == TiffCompression.packBits) {
      data = Uint8List(size);
      _decodePackBits(src, size, data);
    } else if (compression == TiffCompression.deflate ||
        compression == TiffCompression.zip) {
      data = inflate(src.toUint8List(), size);
    } else {
      throw ImageException('Unsupported Compression Type: $compression');
    }

    final yc = _YCbCrToRgb(_yCbCrRef, _yCbCrLuma);
    final yBlack = yc.yBlack;
    final cbBlack = yc.cbBlack;
    final crBlack = yc.crBlack;
    final yScale = yc.yScale;
    final cbScale = yc.cbScale;
    final crScale = yc.crScale;
    final crToR = yc.crToR;
    final cbToB = yc.cbToB;
    final cbToG = yc.cbToG;
    final crToG = yc.crToG;

    final dataSize = data.length;
    var di = 0;
    for (var by = 0; by < blocksY; ++by) {
      for (var bx = 0; bx < blocksX; ++bx, di += unitSize) {
        if (di + unitSize > dataSize) {
          return;
        }
        final cb = (data[di + unitSize - 2] - cbBlack) * cbScale;
        final cr = (data[di + unitSize - 1] - crBlack) * crScale;
        final dr = crToR * cr;
        final dg = cbToG * cb + crToG * cr;
        final db = cbToB * cb;
        for (var j = 0, yi = di; j < subV; ++j) {
          final py = outY + by * subV + j;
          for (var i = 0; i < subH; ++i, ++yi) {
            final px = outX + bx * subH + i;
            if (px >= width || py >= height) {
              continue;
            }
            final lum = (data[yi] - yBlack) * yScale;
            image.setPixelRgb(
                px,
                py,
                (lum + dr).round().clamp(0, 255),
                (lum - dg).round().clamp(0, 255),
                (lum + db).round().clamp(0, 255));
          }
        }
      }
    }
  }

  // Uncompress PackBits data into [dst], until [arraySize] bytes are written
  // or [data] runs out.
  void _decodePackBits(InputBuffer data, int arraySize, List<int> dst) {
    final srcSize = data.length;
    final dstSize = min(arraySize, dst.length);
    var srcCount = 0;
    var dstCount = 0;

    while (dstCount < dstSize && srcCount < srcSize) {
      final b = uint8ToInt8(data[srcCount++]);
      if (b >= 0) {
        // Literal run of b + 1 bytes.
        final n = min(b + 1, min(dstSize - dstCount, srcSize - srcCount));
        for (var i = 0; i < n; ++i) {
          dst[dstCount++] = data[srcCount++];
        }
      } else if (b != -128) {
        // The next byte repeated -b + 1 times.
        if (srcCount >= srcSize) {
          break;
        }
        final repeat = data[srcCount++];
        final n = min(-b + 1, dstSize - dstCount);
        for (var i = 0; i < n; ++i) {
          dst[dstCount++] = repeat;
        }
      }
      // -128 is a no-op.
    }
  }

  int _readTag(int type, [int defaultValue = 0]) {
    if (!hasTag(type)) {
      return defaultValue;
    }
    return tags[type]!.read()?.toInt() ?? 0;
  }

  List<int>? _readTagList(int type) {
    if (!hasTag(type)) {
      return null;
    }
    final tag = tags[type]!;
    final value = tag.read()!;
    return List<int>.generate(tag.count, value.toInt);
  }
}

enum TiffFormat { invalid, uint, int, float }

// The YCbCr to RGB conversion of a TIFF. ReferenceBlackWhite [ref] maps the
// stored codes to Y in [0, 255] and Cb, Cr in [-127, 127]; the [luma]
// coefficients give the RGB weights.
class _YCbCrToRgb {
  final double yBlack;
  final double cbBlack;
  final double crBlack;
  final double yScale;
  final double cbScale;
  final double crScale;
  final double crToR;
  final double cbToB;
  final double cbToG;
  final double crToG;

  factory _YCbCrToRgb(List<double> ref, List<double> luma) {
    final yRange = ref[1] - ref[0];
    final cbRange = ref[3] - ref[2];
    final crRange = ref[5] - ref[4];
    final crToR = 2 - 2 * luma[0];
    final cbToB = 2 - 2 * luma[2];
    return _YCbCrToRgb._(
        ref[0],
        ref[2],
        ref[4],
        255 / (yRange != 0 ? yRange : 1),
        127 / (cbRange != 0 ? cbRange : 1),
        127 / (crRange != 0 ? crRange : 1),
        crToR,
        cbToB,
        luma[2] * cbToB / luma[1],
        luma[0] * crToR / luma[1]);
  }

  _YCbCrToRgb._(
      this.yBlack,
      this.cbBlack,
      this.crBlack,
      this.yScale,
      this.cbScale,
      this.crScale,
      this.crToR,
      this.cbToB,
      this.cbToG,
      this.crToG);
}

enum TiffPhotometricType {
  whiteIsZero, // = 0
  blackIsZero, // = 1
  rgb, // = 2
  palette, // = 3
  transparencyMask, // = 4
  cmyk, // = 5
  yCbCr, // = 6
  reserved7, // = 7
  cieLab, // = 8
  iccLab, // = 9
  ituLab, // = 10
  logL, // = 32844
  logLuv, // = 32845
  colorFilterArray, // = 32803
  linearRaw, // = 34892
  depth, // = 51177
  unknown
}

enum TiffImageType {
  bilevel,
  gray4bit,
  gray,
  grayAlpha,
  palette,
  rgb,
  rgba,
  yCbCrSub,
  generic,
  invalid
}

class TiffCompression {
  static const none = 1;
  static const ccittRle = 2;
  static const ccittFax3 = 3;
  static const ccittFax4 = 4;
  static const lzw = 5;
  static const oldJpeg = 6;
  static const jpeg = 7;
  static const next = 32766;
  static const ccittRlew = 32771;
  static const packBits = 32773;
  static const thunderScan = 32809;
  static const it8ctpad = 32895;
  static const tt8lw = 32896;
  static const it8mp = 32897;
  static const it8bl = 32898;
  static const pixarFilm = 32908;
  static const pixarLog = 32909;
  static const deflate = 32946;
  static const zip = 8;
  static const dcs = 32947;
  static const jbig = 34661;
  static const sgiLog = 34676;
  static const sgiLog24 = 34677;
  static const jp2000 = 34712;

  const TiffCompression(this.value);
  final int value;
}
