import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  group('Filter', () {
    const identity = [0, 0, 0, 0, 1, 0, 0, 0, 0];

    test('convolution keeps the range of the image format', () {
      for (final format in [Format.uint16, Format.uint32]) {
        final image = Image(width: 2, height: 2, format: format);
        final max = image.maxChannelValue;
        for (final p in image) {
          p.setRgb(max, 1000, 0);
        }

        convolution(image, filter: identity);

        expect(image.getPixel(0, 0), equals([max, 1000, 0]));
      }
    });

    test('emboss makes flat areas mid-gray at any bit depth', () {
      for (final format in [
        Format.uint4,
        Format.uint8,
        Format.uint16,
        Format.float32
      ]) {
        final image = Image(width: 2, height: 2, format: format);

        emboss(image);

        expect(image.getPixel(0, 0).rNormalized, closeTo(127 / 255, 0.04),
            reason: format.name);
      }
    });
  });
}
