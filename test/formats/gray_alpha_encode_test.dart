import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  group('grayscale-alpha encoding', () {
    for (final format in Format.values.where((f) => f.index >= 3)) {
      final image = Image(width: 5, height: 3, format: format, numChannels: 2);
      for (final p in image) {
        p
          ..r = image.maxChannelValue * p.x / 4
          ..a = image.maxChannelValue * p.y / 2;
      }

      void expectSame(Image decoded) {
        for (final p in decoded) {
          final s = image.getPixel(p.x, p.y);
          expect(p.rNormalized, closeTo(s.rNormalized, 0.01));
          expect(p.gNormalized, closeTo(s.rNormalized, 0.01));
          expect(p.bNormalized, closeTo(s.rNormalized, 0.01));
          expect(p.aNormalized, closeTo(s.aNormalized, 0.01));
        }
      }

      test('TIFF ${format.name}', () {
        final decoded = decodeTiff(encodeTiff(image))!;
        expect(decoded.numChannels, 2);
        final ifd = decoded.exif.imageIfd;
        // Black is zero, with 2 samples, the second of them alpha.
        expect(ifd['PhotometricInterpretation']?.toInt(), 1);
        expect(ifd['SamplesPerPixel']?.toInt(), 2);
        expect(ifd['ExtraSamples']?.toInt(), 2);
        expectSame(decoded);
      });

      test('BMP ${format.name}', () {
        final bmp = encodeBmp(image);
        expect(bmp[28], 32); // Bits per pixel.
        expectSame(decodeBmp(bmp)!);
      });
    }
  });
}
