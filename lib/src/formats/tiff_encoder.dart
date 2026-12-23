import 'dart:math';
import 'dart:typed_data';

import '../color/format.dart';
import '../exif/exif_data.dart';
import '../exif/ifd_directory.dart';
import '../exif/ifd_value.dart';
import '../image/image.dart';
import '../util/output_buffer.dart';
import '_check_encode.dart';
import 'encoder.dart';
import 'tiff/tiff_image.dart';

/// Encode am [Image] to the TIFF format.
class TiffEncoder extends Encoder {
  @override
  Uint8List encode(Image image, {bool singleFrame = false}) {
    checkEncode(image);
    // TIFF is really just an EXIF structure (or, really, EXIF is just a TIFF
    // structure). Each frame is written as a page, in its own IFD.
    final frames = singleFrame || image.frames.isEmpty ? [image] : image.frames;
    for (final frame in frames) {
      checkEncode(frame);
    }

    final exif = ExifData();
    var size = 0;
    for (var i = 0; i < frames.length; ++i) {
      final ifd = IfdDirectory();
      exif.directories['ifd$i'] = ifd;
      size += _addFrame(ifd, frames[i]) + 0x2000;
      if (frames.length > 1) {
        ifd['SubfileType'] = 2; // A page of a multi-page image.
        ifd['PageNumber'] = [i, frames.length];
      }
    }

    // The pixel data plus room for the IFD entries.
    final out = OutputBuffer(size: size);
    exif.write(out);

    return out.getBytes();
  }

  /// Fills [ifd0] with the tags and pixel data of [image], returning the size
  /// of the pixel data.
  int _addFrame(IfdDirectory ifd0, Image image) {
    if (image.hasExif) {
      ifd0.copy(image.exif.imageIfd);
    }

    // Few programs read under 8 bits per channel except for grayscale and
    // palette images. TIFF palettes are RGB, so can't hold grayscale or alpha.
    final keepsFormat = image.hasPalette
        ? image.numChannels == 3 ||
            (image.numChannels == 4 && image.every((p) => p.aNormalized == 1))
        : image.numChannels == 1;

    // TODO: support encoding HDR images to TIFF.
    // A one channel palette would be written as grayscale, with the indices as
    // the pixel values.
    if (image.isHdrFormat ||
        (image.hasPalette && image.numChannels == 1) ||
        (image.bitsPerChannel < 8 && !keepsFormat)) {
      image = image.convert(format: Format.uint8);
    }

    // 2 channels are grayscale and alpha.
    final type =
        image.numChannels == 1 || (image.numChannels == 2 && !image.hasPalette)
            ? TiffPhotometricType.blackIsZero.index
            : image.hasPalette
                ? TiffPhotometricType.palette.index
                : TiffPhotometricType.rgb.index;

    final nc = image.numChannels;

    ifd0['ImageWidth'] = image.width;
    ifd0['ImageHeight'] = image.height;
    ifd0['BitsPerSample'] = image.bitsPerChannel;
    ifd0['SampleFormat'] = _getSampleFormat(image).index;
    ifd0['SamplesPerPixel'] = image.hasPalette ? 1 : nc;
    ifd0['Compression'] = TiffCompression.none;
    ifd0['PhotometricInterpretation'] = type;
    ifd0['RowsPerStrip'] = image.height;
    ifd0['PlanarConfiguration'] = 1;
    // Layout and codec tags copied from the source EXIF no longer describe the
    // uncompressed strip data written here, and strict readers reject them.
    for (final tag in _staleLayoutTags) {
      ifd0[tag] = null;
    }
    if (!image.hasPalette && (nc == 2 || nc == 4)) {
      // The last channel is unassociated alpha.
      ifd0['ExtraSamples'] = 2;
    }
    ifd0['StripByteCounts'] = image.lengthInBytes;
    var pixels = image.toUint8List();
    if (pixels.length <= 4) {
      // Values of up to 4 bytes are stored inline in the IFD entry, but
      // StripOffsets must hold an offset to the data. Pad so it is written as
      // out-of-line data; StripByteCounts keeps the real length.
      pixels = Uint8List(5)..setRange(0, pixels.length, pixels);
    }
    // The pixel data is written straight from the image, without a copy
    // (unless padded above).
    ifd0['StripOffsets'] = IfdValueUndefined.view(pixels);

    if (image.hasPalette) {
      final p = image.palette!;
      // Only support RGB palettes
      const numCh = 3;
      // The map has a color for every value a pixel can have.
      final numC = 1 << image.bitsPerChannel;
      final numUsed = min(numC, p.numColors);
      final colorMap = Uint16List(numC * numCh);
      for (var c = 0; c < numCh; ++c) {
        for (var i = 0; i < numUsed; ++i) {
          colorMap[c * numC + i] = p.get(i, c).toInt() << 8;
        }
      }
      ifd0['ColorMap'] = colorMap;
    }

    return image.lengthInBytes;
  }

  static const _staleLayoutTags = <Object>[
    'TileWidth',
    'TileLength',
    'TileOffsets',
    'TileByteCounts',
    'SubfileType',
    'OldSubfileType',
    'PageNumber',
    'ExtraSamples',
    'ColorMap',
    'Predictor',
    'FillOrder',
    'T4Options',
    'T6Options',
    'YCbCrCoefficients',
    'YCbCrSubSampling',
    'YCbCrPositioning',
    'JPEGProc',
    'JPEGInterchangeFormat',
    'JPEGInterchangeFormatLength',
    0x014A, // SubIFDs
    0x015B, // JPEGTables
  ];

  TiffFormat _getSampleFormat(Image image) {
    switch (image.formatType) {
      case FormatType.uint:
        return TiffFormat.uint;
      case FormatType.int:
        return TiffFormat.int;
      case FormatType.float:
        return TiffFormat.float;
    }
  }
}
