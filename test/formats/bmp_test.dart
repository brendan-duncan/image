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
  });
}
