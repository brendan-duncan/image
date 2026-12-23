import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  test('images one pixel wide or tall can be filtered and transformed', () {
    final functions = <String, Image Function(Image)>{
      'billboard': billboard,
      'dotScreen': dotScreen,
      'stretchDistortion': stretchDistortion,
      'vignette': vignette,
      'copyRectify': (image) => copyRectify(image,
          topLeft: Point(),
          topRight: Point(image.width - 1),
          bottomLeft: Point(0, image.height - 1),
          bottomRight: Point(image.width - 1, image.height - 1)),
    };
    for (final format in Format.values) {
      for (var numChannels = 1; numChannels <= 4; ++numChannels) {
        for (final (width, height) in [(1, 1), (1, 8), (8, 1)]) {
          final image = Image(
              width: width,
              height: height,
              format: format,
              numChannels: numChannels);
          for (final MapEntry(key: name, value: function)
              in functions.entries) {
            expect(() => function(image.clone()), returnsNormally,
                reason: '$name, $format, $numChannels, ${width}x$height');
          }
        }
      }
    }
  });

  test('vignette keeps the middle of a one pixel image', () {
    final image = Image(width: 1, height: 1)..setPixelRgb(0, 0, 100, 150, 200);

    final pixel = vignette(image).getPixel(0, 0);

    expect([pixel.r, pixel.g, pixel.b], [100, 150, 200]);
  });
}
