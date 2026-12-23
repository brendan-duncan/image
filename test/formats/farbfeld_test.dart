import 'dart:typed_data';

import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  group('farbfeld', () {
    // A 2x1 image, with values that differ in both bytes of each sample.
    final file = Uint8List.fromList([
      ...'farbfeld'.codeUnits,
      ...[0, 0, 0, 2, 0, 0, 0, 1],
      ...[0x12, 0x34, 0x56, 0x78, 0x9a, 0xbc, 0xff, 0xff],
      ...[0, 1, 1, 0, 0xff, 0, 0x80, 0],
    ]);

    test('decode', () {
      final image = decodeFarbfeld(file)!;
      expect(image.width, 2);
      expect(image.height, 1);
      expect(image.format, Format.uint16);
      expect(image.numChannels, 4);
      expect(image.getPixel(0, 0).toList(), [0x1234, 0x5678, 0x9abc, 0xffff]);
      expect(image.getPixel(1, 0).toList(), [1, 0x100, 0xff00, 0x8000]);
    });

    test('encode is lossless', () {
      expect(encodeFarbfeld(decodeFarbfeld(file)!), file);
    });

    test('is found by name and data', () {
      expect(findFormatForData(file), ImageFormat.farbfeld);
      expect(findEncoderForData(file), isA<FarbfeldEncoder>());
      expect(findDecoderForNamedImage('a.ff'), isA<FarbfeldDecoder>());
      expect(findEncoderForNamedImage('a.ff'), isA<FarbfeldEncoder>());
      expect(
          createDecoderForFormat(ImageFormat.farbfeld), isA<FarbfeldDecoder>());
      expect(decodeImage(file)?.width, 2);
    });

    test('converts other formats', () {
      List<num> firstPixel(Image image) =>
          decodeFarbfeld(encodeFarbfeld(image))!.getPixel(0, 0).toList();

      final rgb = Image(width: 1, height: 1)..setPixelRgb(0, 0, 255, 0, 128);
      expect(firstPixel(rgb), [65535, 0, 128 * 257, 65535]);

      final gray = Image(width: 1, height: 1, numChannels: 1)
        ..setPixelRgb(0, 0, 255, 0, 0);
      expect(firstPixel(gray), [65535, 65535, 65535, 65535]);

      final palette = Image(width: 1, height: 1, withPalette: true)
        ..palette!.setRgb(0, 0, 255, 0);
      expect(firstPixel(palette), [0, 65535, 0, 65535]);
    });

    test('truncated and empty images throw', () {
      expect(() => decodeFarbfeld(Uint8List.sublistView(file, 0, 31)),
          throwsA(isA<ImageException>()));
      expect(() => decodeFarbfeld(Uint8List.fromList(file)..[11] = 0),
          throwsA(isA<ImageException>()));
      expect(decodeFarbfeld(Uint8List.sublistView(file, 0, 15)), isNull);
    });

    test('commands', () async {
      final cmd = Command()
        ..decodeFarbfeld(file)
        ..encodeFarbfeld();
      expect((await cmd.execute()).outputBytes, file);
    });
  });
}
