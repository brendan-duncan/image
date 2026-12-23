import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  group('1 channel luminance', () {
    for (final format in Format.values) {
      test('$format', () {
        final image =
            Image(width: 1, height: 1, format: format, numChannels: 1);
        final p = image.getPixel(0, 0)..r = image.maxChannelValue;
        expect(p.luminance, p.r);
        expect(p.luminanceNormalized, 1);
        expect(p.getChannelNormalized(Channel.luminance), 1);

        final c = convertColor(ColorRgb8(255, 255, 255),
            format: format, numChannels: 1);
        expect(c.length, 1);
        expect(c.luminance, c.r);
        expect(c.luminanceNormalized, 1);
      });
    }

    test('palette pixels use the palette color', () {
      final image = Image(width: 1, height: 1, withPalette: true)
        ..palette!.setRgb(0, 0, 200, 0);
      expect(image.getPixel(0, 0).luminance, closeTo(0.587 * 200, 1e-9));
    });

    test('mask has the same strength as an RGB mask', () {
      for (final v in [0, 64, 128, 255]) {
        num filled(int numChannels) {
          final mask = Image(width: 1, height: 1, numChannels: numChannels);
          mask.getPixel(0, 0)
            ..r = v
            ..g = v
            ..b = v;
          final image = Image(width: 1, height: 1);
          fill(image, color: ColorRgb8(255, 0, 0), mask: mask);
          return image.getPixel(0, 0).r;
        }

        expect(filled(1), closeTo(v, 1));
        expect(filled(3), closeTo(v, 1));
      }
    });

    test('maskFlood as a mask', () {
      final image = Image(width: 4, height: 1)
        ..setPixelRgb(2, 0, 0, 0, 255)
        ..setPixelRgb(3, 0, 0, 0, 255);
      final mask = Image.fromBytes(
          width: 4,
          height: 1,
          bytes: maskFlood(image, 0, 0).buffer,
          numChannels: 1);
      fill(image, color: ColorRgb8(255, 0, 0), mask: mask);
      expect([for (final p in image) p.r], [255, 255, 0, 0]);
      expect([for (final p in image) p.b], [0, 0, 255, 255]);
    });
  });
}
