import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  test('writing r, g and b of a gray+alpha pixel writes the gray once', () {
    for (final format in Format.values) {
      final image = Image(width: 1, height: 1, format: format, numChannels: 2);
      final max = image.maxChannelValue;
      final p = image.getPixel(0, 0)
        ..r = max
        ..a = max
        // Only r sets the gray, the same as setPixelRgba.
        ..g = 0
        ..b = 0;
      expect([p.r, p.g, p.b, p.a], [max, max, max, max], reason: '$format');
    }
  });

  test('writing g and b of a gray+alpha color does not change the gray', () {
    for (final format in Format.values) {
      final c =
          convertColor(ColorRgb8(0, 0, 0), format: format, numChannels: 2);
      final max = c.maxChannelValue;
      c
        ..r = max
        ..a = max
        ..g = 0
        ..b = 0;
      expect(c.length, 2, reason: '$format');
      expect([c.r, c.g, c.b, c.a], [max, max, max, max], reason: '$format');

      c.setRgba(max, 0, 0, 0);
      expect([c.r, c.g, c.b, c.a], [max, max, max, 0], reason: '$format');
    }
  });

  test('filters are applied once to a gray+alpha image', () {
    final filters = <String, Image Function(Image)>{
      'gamma': (image) => gamma(image, gamma: 1.5),
      'sepia': sepia,
      'monochrome': monochrome,
      'contrast': (image) => contrast(image, contrast: 150),
      'normalize': (image) => normalize(image, min: 10, max: 200),
      'solarize': (image) => solarize(image, threshold: 100),
    };
    for (final MapEntry(key: name, value: filter) in filters.entries) {
      final grayAlpha = Image(width: 4, height: 4, numChannels: 2);
      // RGBA, because normalize counts alpha when finding the range.
      final rgba = Image(width: 4, height: 4, numChannels: 4);
      for (var i = 0; i < 16; ++i) {
        final v = 20 + i * 13;
        grayAlpha.getPixel(i % 4, i ~/ 4).setRgba(v, v, v, 255);
        rgba.setPixelRgba(i % 4, i ~/ 4, v, v, v, 255);
      }

      final actual = filter(grayAlpha);
      final expected = filter(rgba);

      for (final p in actual) {
        // Filters that tint the color keep the red channel as the gray.
        expect(p.r, closeTo(expected.getPixel(p.x, p.y).r, 1), reason: name);
      }
    }
  });
}
