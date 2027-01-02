import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  const size = 6;
  final mask = Image(width: size, height: size)
    ..clear(ColorRgb8(255, 255, 255));

  Image fillAll(Image image, Color color,
          {num radius = 0, bool alphaBlend = true, Image? mask}) =>
      fillRect(image,
          x1: 0,
          y1: 0,
          x2: size - 1,
          y2: size - 1,
          color: color,
          radius: radius,
          alphaBlend: alphaBlend,
          mask: mask);

  final fills = <String, Image Function(Image, Color)>{
    'fill with a mask': (image, color) => fill(image, color: color, mask: mask),
    'fillFlood': (image, color) => fillFlood(image, x: 0, y: 0, color: color),
    'fillFlood with a mask': (image, color) =>
        fillFlood(image, x: 0, y: 0, color: color, mask: mask),
    'fillRect': fillAll,
    'fillRect with rounded corners': (image, color) =>
        fillAll(image, color, radius: 1),
    'fillRect without alphaBlend': (image, color) =>
        fillAll(image, color, alphaBlend: false),
    'fillRect with a mask': (image, color) => fillAll(image, color, mask: mask),
  };

  List<num> center(Image image) {
    final p = image.getPixel(size ~/ 2, size ~/ 2);
    return [p.rNormalized, p.gNormalized, p.bNormalized, p.aNormalized];
  }

  for (final MapEntry(key: name, value: fillWith) in fills.entries) {
    test('$name converts the color to the format of the image', () {
      for (final format in Format.values) {
        for (final color in [
          ColorRgb8(255, 0, 255),
          ColorUint16.rgb(65535, 0, 65535),
          ColorFloat32.rgb(1, 0, 1)
        ]) {
          final image =
              Image(width: size, height: size, format: format, numChannels: 4)
                ..clear(ColorRgba8(0, 255, 0, 255));
          expect(center(fillWith(image, color)), [1, 0, 1, 1],
              reason: '$format from ${color.format}');
        }
      }
    });
  }

  test('fillRect blends a translucent color the same at any bit depth', () {
    final color = ColorRgba8(255, 0, 0, 128);
    for (final format in [Format.uint8, Format.uint16, Format.float32]) {
      for (final radius in [0, 1]) {
        final image =
            Image(width: size, height: size, format: format, numChannels: 4)
              ..clear(ColorRgba8(0, 0, 0, 255));
        final result = center(fillAll(image, color, radius: radius));
        expect(result[0], closeTo(128 / 255, 0.01), reason: '$format $radius');
        expect(result.sublist(1), [0, 0, 1], reason: '$format $radius');
      }
    }
  });
}
