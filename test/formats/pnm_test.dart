import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

// Known dimensions of the test files, so a decoder regression that changes
// the reported size is caught.
const _expectedSize = <String, List<int>>{
  'test.pbm': [24, 7],
  'test.pgm': [24, 7],
  'test.ppm': [4, 4],
  'z00n2c08.pnm': [32, 32],
};

void main() {
  group('Format', () {
    final dir = Directory('test/_data/pnm');
    if (!dir.existsSync()) {
      return;
    }
    final files = dir.listSync();

    group('pnm', () {
      for (final f in files.whereType<File>()) {
        final name = f.uri.pathSegments.last;
        test(name, () async {
          final bytes = f.readAsBytesSync();

          final decoder = PnmDecoder();
          expect(decoder.isValidFile(bytes), isTrue);

          final image = decoder.decode(bytes);
          expect(image, isNotNull);

          await encodePngFile('$testOutputPath/pnm/$name.png', image!);

          // The decoded image has the expected dimensions.
          final size = _expectedSize[name];
          if (size != null) {
            expect(image.width, equals(size[0]), reason: '$name width');
            expect(image.height, equals(size[1]), reason: '$name height');
          }

          // Decoding is deterministic: a second decode yields identical pixels.
          final image2 = PnmDecoder().decode(bytes)!;
          expect(hashImage(image2), equals(hashImage(image)),
              reason: '$name re-decode');
        });
      }
    });
  });

  // Binary PGM/PPM samples are 2 bytes, most significant first, when the
  // maxval is greater than 255.
  group('pnm 16-bit', () {
    test('P5', () {
      final bytes = Uint8List.fromList([
        ...'P5\n2 1\n65535\n'.codeUnits,
        0x12, 0x34, 0xff, 0x01, //
      ]);
      final image = PnmDecoder().decode(bytes)!;
      expect(image.format, equals(Format.uint16));
      expect(image.getPixel(0, 0).r, equals(0x1234));
      expect(image.getPixel(1, 0).r, equals(0xff01));
    });

    test('P6', () {
      final bytes = Uint8List.fromList([
        ...'P6\n2 1\n65535\n'.codeUnits,
        0x12, 0x34, 0xab, 0xcd, 0xff, 0xff, //
        0x00, 0x00, 0x01, 0x00, 0x80, 0x00, //
      ]);
      final image = PnmDecoder().decode(bytes)!;
      expect(image.format, equals(Format.uint16));
      final p0 = image.getPixel(0, 0);
      expect([p0.r, p0.g, p0.b], equals([0x1234, 0xabcd, 0xffff]));
      final p1 = image.getPixel(1, 0);
      expect([p1.r, p1.g, p1.b], equals([0x0000, 0x0100, 0x8000]));
    });

    test('truncated', () {
      final bytes = Uint8List.fromList([
        ...'P5\n2 1\n65535\n'.codeUnits,
        0x12, 0x34, 0xff, //
      ]);
      expect(
          () => PnmDecoder().decode(bytes),
          throwsA(isA<ImageException>()
              .having((e) => e.message, 'message', contains('Truncated'))));
    });
  });

  group('pnm', () {
    // Samples range from 0 to maxval and are scaled to the image format.
    test('maxval scaling', () {
      final p5 = Uint8List.fromList([
        ...'P5\n3 1\n1023\n'.codeUnits,
        0x03, 0xff, 0x00, 0x00, 0x02, 0x00, //
      ]);
      final image = PnmDecoder().decode(p5)!;
      expect(image.format, equals(Format.uint16));
      expect(image.getPixel(0, 0).r, equals(65535));
      expect(image.getPixel(1, 0).r, equals(0));
      expect(image.getPixel(2, 0).r, equals(32800));

      final p2 = Uint8List.fromList('P2\n2 1\n100\n100 50\n'.codeUnits);
      final image2 = PnmDecoder().decode(p2)!;
      expect(image2.format, equals(Format.uint8));
      expect(image2.getPixel(0, 0).r, equals(255));
      expect(image2.getPixel(1, 0).r, equals(128));
    });

    // Binary data starts after a single whitespace, which needn't be a
    // newline, and may begin with whitespace or newline bytes.
    test('binary header', () {
      final bytes = Uint8List.fromList([
        ...'P5 # comment\n3 1 255 '.codeUnits,
        0x0a, 0x20, 0x23, //
      ]);
      final image = PnmDecoder().decode(bytes)!;
      expect(image.width, equals(3));
      expect(image.getPixel(0, 0).r, equals(0x0a));
      expect(image.getPixel(1, 0).r, equals(0x20));
      expect(image.getPixel(2, 0).r, equals(0x23));
    });

    // In PBM, 1 is black and 0 is white.
    test('P1', () {
      final bytes = Uint8List.fromList('P1\n3 2\n1 0 1\n010\n'.codeUnits);
      final image = PnmDecoder().decode(bytes)!;
      final values = [
        for (var y = 0; y < 2; ++y)
          for (var x = 0; x < 3; ++x) image.getPixel(x, y).r
      ];
      expect(values, equals([0, 1, 0, 1, 0, 1]));
    });

    test('P4', () {
      final bytes = Uint8List.fromList([
        ...'P4\n10 2\n'.codeUnits,
        0xa0, 0x40, 0x00, 0xc0, //
      ]);
      expect(PnmDecoder().isValidFile(bytes), isTrue);
      final image = PnmDecoder().decode(bytes)!;
      final values = [
        for (var y = 0; y < 2; ++y)
          for (var x = 0; x < 10; ++x) image.getPixel(x, y).r
      ];
      expect(
          values,
          equals([
            0, 1, 0, 1, 1, 1, 1, 1, 1, 0, //
            1, 1, 1, 1, 1, 1, 1, 1, 0, 0, //
          ]));
    });
  });
}
