import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

void main() {
  group('TIFF strip encoding', () {
    for (final size in [(1, 1), (1, 5), (16, 16), (17, 19), (2194, 1234)]) {
      test('${size.$1}x${size.$2} preserves pixels without tile tags', () {
        final image = _image(size.$1, size.$2);
        final bytes = encodeTiff(image);
        final ifd = ExifData.fromInputBuffer(InputBuffer(bytes)).imageIfd;

        for (final tag in _tileTags) {
          expect(ifd[tag], isNull, reason: tag);
        }
        expect(ifd['RowsPerStrip']!.toInt(), image.height);
        expect(ifd['StripByteCounts']!.toInt(), image.lengthInBytes);
        final offset = ifd['StripOffsets']!.toInt();
        expect(bytes.sublist(offset, offset + image.lengthInBytes),
            image.toUint8List());

        final decoded = decodeTiff(bytes)!;
        expect(imagesAreEqual(image, decoded), isTrue);
      });
    }

    // Pixel data of 4 bytes or less must still be written out of line, since
    // StripOffsets holds an offset rather than the data itself.
    for (final (w, h, nc) in [
      (1, 1, 1),
      (4, 1, 1),
      (1, 4, 1),
      (5, 1, 1),
      (2, 1, 2),
      (1, 1, 4),
      (1, 1, 3),
    ]) {
      test('${w}x$h with $nc channels round-trips', () {
        final image = _image(w, h, numChannels: nc);
        final decoded = decodeTiff(encodeTiff(image))!;
        expect(imagesAreEqual(image, decoded), isTrue);
      });
    }

    test('removes copied tile tags without changing the source EXIF', () {
      final image = _image(17, 19);
      final sourceIfd = image.exif.imageIfd;
      sourceIfd['Software'] = 'TIFF strip regression';
      sourceIfd['TileWidth'] = 32;
      sourceIfd['TileLength'] = 32;
      sourceIfd['TileOffsets'] = [12345, 23456];
      sourceIfd['TileByteCounts'] = [4096, 4096];
      sourceIfd['ExtraSamples'] = 2;
      sourceIfd['Predictor'] = 2;
      sourceIfd['FillOrder'] = 2;
      sourceIfd['ColorMap'] = [0, 0, 0];
      sourceIfd['YCbCrSubSampling'] = 2;
      for (final tag in _staleTags) {
        expect(sourceIfd[tag], isNotNull, reason: tag);
      }
      final sourceExif = image.exif.toString();

      final bytes = encodeTiff(image);
      final ifd = ExifData.fromInputBuffer(InputBuffer(bytes)).imageIfd;
      for (final tag in _staleTags) {
        expect(ifd[tag], isNull, reason: tag);
      }
      expect(ifd['Software']!.toString(), 'TIFF strip regression');
      expect(image.exif.toString(), sourceExif);
      expect(imagesAreEqual(image, decodeTiff(bytes)!), isTrue);
    });

    test('writes every frame as a page', () {
      final image = _image(17, 19)..exif.imageIfd['PageNumber'] = [0, 1];
      image.exif.exifIfd['DateTimeOriginal'] = '2026:11:23 12:00:00';
      image.addFrame(_image(5, 7, numChannels: 4)..exif = image.exif);
      image.addFrame(_image(9, 3)..exif = image.exif);

      final bytes = encodeTiff(image);
      final exif = ExifData.fromInputBuffer(InputBuffer(bytes));
      for (var i = 0; i < 3; ++i) {
        final ifd = exif['ifd$i'];
        expect(ifd['SubfileType']!.toInt(), 2);
        expect(ifd['PageNumber']!.toInt(), i);
        expect(ifd['PageNumber']!.toInt(1), 3);
        expect(ifd.sub['exif']['DateTimeOriginal'].toString(),
            '2026:11:23 12:00:00');
      }

      final decoded = decodeTiff(bytes)!;
      expect(decoded.numFrames, 3);
      for (var i = 0; i < 3; ++i) {
        expect(imagesAreEqual(image.frames[i], decoded.frames[i]), isTrue);
      }

      final single = decodeTiff(encodeTiff(image, singleFrame: true))!;
      expect(single.numFrames, 1);
      expect(single.exif.imageIfd['PageNumber'], isNull);
      expect(imagesAreEqual(image, single), isTrue);
    });

    test('writes ExtraSamples for alpha channels', () {
      final image = _image(5, 7, numChannels: 4);
      final bytes = encodeTiff(image);
      final ifd = ExifData.fromInputBuffer(InputBuffer(bytes)).imageIfd;
      expect(ifd['SamplesPerPixel']!.toInt(), 4);
      expect(ifd['ExtraSamples']!.toInt(), 2);
      expect(imagesAreEqual(image, decodeTiff(bytes)!), isTrue);
    });

    test('images under 8 bits per channel can be decoded again', () {
      for (final format in [Format.uint1, Format.uint2, Format.uint4]) {
        for (var numChannels = 1; numChannels <= 4; ++numChannels) {
          for (final withPalette in [false, true]) {
            if (withPalette && numChannels < 3) continue;
            final image = Image(
                width: 9,
                height: 3,
                format: format,
                numChannels: numChannels,
                withPalette: withPalette);
            final max = image.maxChannelValue.toInt();
            if (withPalette) {
              final palette = image.palette!;
              for (var i = 0; i < palette.numColors; ++i) {
                palette.setRgba(i, i * 17 % 256, 255 - i, i * 5 % 256, 255);
              }
            }
            var i = 0;
            for (final p in image) {
              if (withPalette) {
                p.index = i++ % (max + 1);
              } else {
                for (var c = 0; c < numChannels; ++c) {
                  p[c] = (i++) % (max + 1);
                }
              }
            }

            final decoded = decodeTiff(encodeTiff(image))!;

            final reason = '$format, $numChannels channels, $withPalette';
            final keepsFormat = withPalette || numChannels == 1;
            expect(decoded.format, keepsFormat ? format : Format.uint8,
                reason: reason);
            expect(decoded.hasPalette, withPalette, reason: reason);
            for (final p in image) {
              final q = decoded.getPixel(p.x, p.y);
              for (var c = 0; c < numChannels; ++c) {
                final expected =
                    withPalette ? [p.r, p.g, p.b, p.a][c] / 255 : p[c] / max;
                final actual = withPalette ? [q.r, q.g, q.b, q.a][c] : q[c];
                expect(actual / q.maxChannelValue, closeTo(expected, 0.01),
                    reason: reason);
              }
            }
          }
        }
      }
    });

    test('low bit depth palettes with transparency are expanded', () {
      final image = Image(
          width: 4,
          height: 1,
          format: Format.uint2,
          numChannels: 4,
          withPalette: true);
      image.palette!
        ..setRgba(0, 10, 20, 30, 0)
        ..setRgba(1, 40, 50, 60, 255);
      image.setPixelIndex(1, 0, 1);
      final decoded = decodeTiff(encodeTiff(image))!;
      expect(decoded.hasPalette, isFalse);
      expect(decoded.getPixel(0, 0).toList(), [10, 20, 30, 0]);
      expect(decoded.getPixel(1, 0).toList(), [40, 50, 60, 255]);
    });

    test('the color map has a color for every pixel value', () {
      for (final (format, count) in [
        (Format.uint1, 2),
        (Format.uint2, 4),
        (Format.uint4, 16),
        (Format.uint8, 256)
      ]) {
        final image = Image(
            width: 3,
            height: 1,
            format: format,
            palette: PaletteUint8(2, 3)..setRgb(1, 10, 20, 30))
          ..setPixelIndex(1, 0, 1);
        final bytes = encodeTiff(image);
        final ifd = ExifData.fromInputBuffer(InputBuffer(bytes)).imageIfd;
        expect(ifd['ColorMap']!.length, count * 3);
        expect(decodeTiff(bytes)!.getPixel(1, 0).toList(), [10, 20, 30]);
      }
    });
  });
}

const _tileTags = ['TileWidth', 'TileLength', 'TileOffsets', 'TileByteCounts'];

const _staleTags = [
  ..._tileTags,
  'ExtraSamples',
  'Predictor',
  'FillOrder',
  'ColorMap',
  'YCbCrSubSampling',
];

Image _image(int width, int height, {int numChannels = 3}) {
  final image = Image(width: width, height: height, numChannels: numChannels);
  for (final p in image) {
    p
      ..r = (p.x * 17 + p.y * 3 + 10) % 256
      ..g = (p.x * 5 + p.y * 11 + 20) % 256
      ..b = (p.x * 13 + p.y * 7 + 30) % 256
      ..a = (p.x * 29 + p.y * 19 + 40) % 256;
  }
  return image;
}
