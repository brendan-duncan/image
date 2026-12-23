import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

void main() {
  group('Format', () {
    group('bmp', () {
      final dir = Directory('test/_data/bmp');
      final files = dir.listSync().whereType<File>();
      for (var f in files.whereType<File>()) {
        if (!f.path.endsWith('.bmp')) {
          continue;
        }

        final name = f.uri.pathSegments.last;
        test(name, () async {
          final image = await (Command()
                ..decodeBmp(f.readAsBytesSync())
                ..writeToFile('$testOutputPath/bmp/$name.bmp'))
              .getImage();
          expect(image, isNotNull);

          final image2 = await (Command()
                ..decodeBmpFile('$testOutputPath/bmp/$name.bmp')
                ..writeToFile('$testOutputPath/bmp/${name}2.bmp'))
              .getImage();
          expect(image2, isNotNull);

          testImageEquals(image2!, image!);
        });
      }

      // Issue #729: a non-BMP file that merely starts with the 'BM' signature
      // should be rejected rather than misdetected as a BMP and crashing.
      test('rejects a non-BMP file with a BM signature', () {
        final notBmp = Uint8List.fromList([
          0x42, 0x4d, 0x4c, 0x00, 0x00, 0x00, 0x00, 0x00, //
          0x00, 0x00, 0x1a, 0x00, 0x00, 0x00, 0x0c, 0x00, //
          0x18, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, //
        ]);
        expect(decodeBmp(notBmp), isNull);
        expect(() => decodeImage(notBmp), returnsNormally);
      });

      // Issue #517: valid RLE BMPs from the Bitmap Test Suite failed to
      // decode. The decoder treated compressed rows as uncompressed.
      test('decodes BI_RLE8 encoded and absolute runs', () {
        final bmp = _rleBmp(
          width: 4,
          height: 2,
          bitsPerPixel: 8,
          compression: 1,
          palette: [
            [0, 0, 0],
            [255, 0, 0],
            [0, 255, 0],
          ],
          data: [
            4, 1, 0, 0, // bottom row: four red pixels
            0, 3, 2, 1, 2, 0, // top row absolute: green, red, green, pad
            0, 1,
          ],
        );
        final image = decodeBmp(Uint8List.fromList(bmp))!;
        expect(image.width, 4);
        expect(image.height, 2);
        for (var x = 0; x < 4; ++x) {
          expect([image.getPixel(x, 1).r, image.getPixel(x, 1).g], [255, 0]);
        }
        expect([image.getPixel(0, 0).r, image.getPixel(0, 0).g], [0, 255]);
        expect([image.getPixel(1, 0).r, image.getPixel(1, 0).g], [255, 0]);
        expect([image.getPixel(2, 0).r, image.getPixel(2, 0).g], [0, 255]);
      });

      test('decodes BI_RLE4 runs and a delta skip', () {
        final bmp = _rleBmp(
          width: 4,
          height: 2,
          bitsPerPixel: 4,
          compression: 2,
          palette: [
            [0, 0, 0],
            [0, 0, 255],
            [255, 255, 0],
          ],
          data: [
            4, 0x11, 0, 0, // bottom row: four blue pixels
            0, 2, 1, 0, // delta right 1, up 0 on the top row
            2, 0x22, // two yellow pixels
            0, 1,
          ],
        );
        final image = decodeBmp(Uint8List.fromList(bmp))!;
        expect([image.getPixel(0, 1).b, image.getPixel(3, 1).b], [255, 255]);
        expect([image.getPixel(0, 0).r, image.getPixel(0, 0).g], [0, 0]);
        expect([image.getPixel(1, 0).r, image.getPixel(1, 0).g], [255, 255]);
        expect([image.getPixel(2, 0).r, image.getPixel(2, 0).g], [255, 255]);
      });

      test('encodes 24-bit RGB as BI_RGB with padded BGR rows', () {
        final image = Image(width: 2, height: 2)
          ..setPixelRgb(0, 0, 1, 2, 3)
          ..setPixelRgb(1, 0, 4, 5, 6)
          ..setPixelRgb(0, 1, 7, 8, 9)
          ..setPixelRgb(1, 1, 10, 11, 12);
        final bmp = encodeBmp(image);
        final header = ByteData.sublistView(bmp);
        expect(header.getUint16(28, Endian.little), 24);
        expect(header.getUint32(30, Endian.little), 0); // BI_RGB
        expect(bmp.sublist(54, 70), everyElement(0)); // V5 channel masks

        // Each bottom-up row has two BGR triples and two padding bytes.
        final offset = header.getUint32(10, Endian.little);
        expect(header.getInt32(22, Endian.little), 2);
        expect(header.getUint32(34, Endian.little), 16);
        expect(bmp.length, offset + 16);
        expect(bmp.sublist(offset, offset + 8), [9, 8, 7, 12, 11, 10, 0, 0]);
        expect(bmp.sublist(offset + 8, offset + 16), [3, 2, 1, 6, 5, 4, 0, 0]);
      });

      test('encodes 32-bit RGBA with bitfields and alpha', () {
        final image = Image(width: 1, height: 1, numChannels: 4)
          ..setPixelRgba(0, 0, 12, 34, 56, 78);
        final bmp = encodeBmp(image);
        final header = ByteData.sublistView(bmp);
        expect(header.getUint16(28, Endian.little), 32);
        expect(header.getUint32(30, Endian.little), 3); // BI_BITFIELDS
        expect(header.getUint32(66, Endian.little), 0xff000000); // alpha mask
        testImageEquals(image, decodeBmp(bmp)!);
      });

      test('uint1', () async {
        await (Command()
              ..createImage(width: 256, height: 256)
              ..filter((image) {
                for (final p in image) {
                  p
                    ..r = p.x % 255
                    ..g = p.y % 255;
                }
                return image;
              })
              ..grayscale()
              ..quantize(numberOfColors: 2, dither: DitherKernel.floydSteinberg)
              ..convert(format: Format.uint1, withPalette: true)
              ..writeToFile('$testOutputPath/bmp/bmp_1.bmp'))
            .execute();
      });

      test('uint4', () async {
        await (Command()
              ..createImage(width: 256, height: 256, format: Format.uint4)
              ..filter((image) {
                for (final p in image) {
                  p
                    ..r = p.x ~/ p.maxChannelValue
                    ..g = p.y ~/ p.maxChannelValue
                    ..a = p.maxChannelValue - (p.y ~/ p.maxChannelValue);
                }
                return image;
              })
              ..writeToFile('$testOutputPath/bmp/bmp_16.bmp'))
            .execute();
      });
    });

    test('8-bit grayscale keeps black and white', () {
      final img = Image(width: 4, height: 2, numChannels: 1);
      for (final p in img) {
        p.r = (p.x + p.y).isEven ? 255 : 0;
      }
      final bmp = encodeBmp(img);
      final back = decodeBmp(bmp)!;
      for (final p in back) {
        final v = (p.x + p.y).isEven ? 255 : 0;
        expect([p.r, p.g, p.b], equals([v, v, v]));
      }
      final header = ByteData.sublistView(bmp);
      expect(header.getUint32(46, Endian.little), 256); // biClrUsed
    });

    test('8-bit palette keeps the last of 256 colors', () {
      final palette = PaletteUint8(256, 3);
      for (var i = 0; i < 256; ++i) {
        palette.setRgb(i, i, 255 - i, 100);
      }
      final img =
          Image(width: 256, height: 1, withPalette: true, palette: palette);
      for (final p in img) {
        p.index = p.x;
      }
      final back = decodeBmp(encodeBmp(img))!;
      for (final p in back) {
        expect([p.r, p.g, p.b], equals([p.x, 255 - p.x, 100]));
      }
    });

    test('8-bit grayscale round trip', () {
      final img = Image(width: 4, height: 2, numChannels: 1);
      for (final p in img) {
        p.r = p.x * 60 + p.y;
      }
      final original = img.clone();
      final bmp = encodeBmp(img);
      final header = ByteData.sublistView(bmp);
      expect(header.getUint16(28, Endian.little), 8);
      expect(header.getUint32(30, Endian.little), 0); // BI_RGB
      final back = decodeBmp(bmp)!;
      testImageEquals(img, original);
      for (final p in back) {
        final v = p.x * 60 + p.y;
        expect([p.r, p.g, p.b], equals([v, v, v]));
      }
    });

    test('images under 8 bits per channel keep their pixels', () {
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

            final decoded = decodeBmp(encodeBmp(image))!;

            final reason = '$format, $numChannels channels, $withPalette';
            for (final p in image) {
              final q = decoded.getPixel(p.x, p.y);
              double source(int c) =>
                  withPalette ? [p.r, p.g, p.b, p.a][c] / 255 : p[c] / max;
              // 1 and 2 channels are grayscale, and grayscale and alpha.
              final expected = [
                source(0),
                source(numChannels < 3 ? 0 : 1),
                source(numChannels < 3 ? 0 : 2),
                if (numChannels == 2) source(1),
                if (numChannels == 4) source(3),
                if (numChannels.isOdd) 1.0,
              ];
              final actual = [q.r, q.g, q.b, q.a];
              for (var c = 0; c < 4; ++c) {
                // A decoded grayscale image only has the one channel.
                final v = decoded.numChannels == 1 && c > 0 && c < 3
                    ? actual[0]
                    : actual[c];
                final value = decoded.numChannels == 1 && c == 3
                    ? 1.0
                    : v / q.maxChannelValue;
                expect(value, closeTo(expected[c], 0.01), reason: reason);
              }
            }
          }
        }
      }
    });

    test('2 bit images and 4 bit grayscale are written with 4 bits', () {
      for (final (format, numChannels, withPalette) in [
        (Format.uint2, 1, false),
        (Format.uint2, 3, true),
        (Format.uint4, 1, false),
      ]) {
        // Rows of 5 pixels take 3 bytes, and are padded to 4.
        final image = Image(
            width: 5,
            height: 3,
            format: format,
            numChannels: numChannels,
            withPalette: withPalette);
        final numValues = format == Format.uint2 ? 4 : 16;
        for (var i = 0; withPalette && i < numValues; ++i) {
          image.palette!.setRgb(i, 200 - i * 50, i * 10, i * 60);
        }
        for (final p in image) {
          p.index = (p.x + p.y * 5) % numValues;
        }

        final bytes = encodeBmp(image);
        final reason = '$format, $numChannels channels, $withPalette';
        expect(bytes[28], 4, reason: reason);
        final decoded = decodeBmp(bytes)!;
        expect(decoded.format, Format.uint4);
        for (final p in image) {
          final q = decoded.getPixel(p.x, p.y);
          final v = (p.rNormalized * 255).round();
          expect(
              [q.r, q.g, q.b], numChannels == 1 ? [v, v, v] : [p.r, p.g, p.b],
              reason: reason);
        }
      }
    });

    test('a palette of grays keeps its grays', () {
      for (final format in [
        Format.uint1,
        Format.uint2,
        Format.uint4,
        Format.uint8
      ]) {
        final image = Image(
            width: 2,
            height: 1,
            format: format,
            numChannels: 1,
            withPalette: true);
        image.palette!
          ..setRgb(0, 201, 0, 0)
          ..setRgb(1, 77, 0, 0);
        image.setPixelIndex(1, 0, 1);
        final decoded = decodeBmp(encodeBmp(image))!;
        for (final (x, v) in [(0, 201), (1, 77)]) {
          final p = decoded.getPixel(x, 0);
          expect([p.r, p.g, p.b], [v, v, v], reason: '$format');
        }
      }
    });
  });
}

List<int> _rleBmp({
  required int width,
  required int height,
  required int bitsPerPixel,
  required int compression,
  required List<List<int>> palette,
  required List<int> data,
}) {
  final paletteBytes = palette.length * 4;
  final offset = 14 + 40 + paletteBytes;
  final fileSize = offset + data.length;
  final out = BytesBuilder();
  void u16(int v) {
    out.add([v & 0xff, (v >> 8) & 0xff]);
  }

  void u32(int v) {
    out.add([
      v & 0xff,
      (v >> 8) & 0xff,
      (v >> 16) & 0xff,
      (v >> 24) & 0xff,
    ]);
  }

  out.add([0x42, 0x4d]);
  u32(fileSize);
  u32(0);
  u32(offset);
  u32(40);
  u32(width);
  u32(height);
  u16(1);
  u16(bitsPerPixel);
  u32(compression);
  u32(data.length);
  u32(0);
  u32(0);
  u32(palette.length);
  u32(0);
  for (final c in palette) {
    out.add([c[2], c[1], c[0], 0]);
  }
  out.add(data);
  return out.takeBytes();
}
