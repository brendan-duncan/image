import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  group('Image', () {
    test('clear sets every pixel in every format', () {
      final color = ColorRgba8(255, 0, 255, 255);
      for (final format in Format.values) {
        for (var nc = 1; nc <= 4; nc++) {
          final image =
              Image(width: 3, height: 2, format: format, numChannels: nc);
          final max = image.maxChannelValue;
          // 2 channels are grayscale and alpha.
          final expected = [
            [max],
            [max, max],
            [max, 0, max],
            [max, 0, max, max]
          ][nc - 1];

          image.clear(color);
          for (final p in image) {
            expect(p, equals(expected), reason: '${format.name} $nc');
          }

          image.clear();
          for (final p in image) {
            expect(p, everyElement(0), reason: '${format.name} $nc');
          }
        }
      }
    });

    test('clear with a color without alpha is opaque in every format', () {
      for (final format in Format.values) {
        for (final nc in [2, 4]) {
          final image =
              Image(width: 3, height: 2, format: format, numChannels: nc);
          final max = image.maxChannelValue;
          final expected = nc == 2 ? [max, max] : [max, 0, 0, max];

          final color = ColorRgb8(255, 0, 0);
          for (final c in [color, color.convert(format: format)]) {
            image.clear(c);
            for (final p in image) {
              expect(p, equals(expected), reason: '${format.name} $nc');
            }
          }
        }
      }
    });

    test('fill writes the index of a low bit depth palette image', () {
      for (final format in [Format.uint1, Format.uint2, Format.uint4]) {
        final image =
            Image(width: 3, height: 2, format: format, withPalette: true);

        // The first channel of a plain color is the palette index.
        fill(image, color: ColorRgb8(1, 0, 0));

        for (final p in image) {
          expect(p.index, equals(1), reason: format.name);
        }
      }
    });

    test('copyExpandCanvas uses the background color of a 16 bit image', () {
      final image = Image(width: 1, height: 1, format: Format.uint16);

      final expanded = copyExpandCanvas(image,
          newWidth: 3, newHeight: 3, backgroundColor: ColorRgb8(255, 0, 0));

      expect(expanded.getPixel(0, 0), equals([65535, 0, 0]));
    });
  });
}
