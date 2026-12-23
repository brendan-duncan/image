import 'dart:io';
import 'dart:math';

import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

void main() {
  group('Transform', () {
    test('copyCropSquircle', () {
      final image = decodeTestImage('png/buck_24.png').convert(numChannels: 4);
      final result = copyCropSquircle(image);
      File('$testOutputPath/transform/copyCropSquircle.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(encodePng(result));
      expect([result.width, result.height], [186, 186]);
      expect(result.getPixel(0, 0).a, 0);
      // The center of the image, unchanged.
      for (var y = 60; y < 120; ++y) {
        for (var x = 60; x < 120; ++x) {
          expect(result.getPixel(x, y), equals(image.getPixel(x + 57, y)));
        }
      }
    });

    for (final size in [1, 7, 64, 101]) {
      for (final exponent in [2, 5]) {
        test('copyCropSquircle size $size exponent $exponent', () {
          final image =
              solidImage(size, size, ColorRgb8(10, 200, 90), numChannels: 4);
          final result = copyCropSquircle(image, exponent: exponent);
          var area = 0.0;
          for (final p in result) {
            area += p.aNormalized;
            // Every quarter has the same shape.
            final q = result.getPixel(size - 1 - p.x, p.y);
            expect(p.a, q.a);
            expect(p.a, result.getPixel(p.y, p.x).a);
            if (p.a > 0) {
              expect([p.r, p.g, p.b], [10, 200, 90]);
            }
          }
          // Of the superellipse: pi / 4, and 0.9501 for n = 5.
          final expected = exponent == 2 ? pi / 4 : 0.9501;
          expect(area / (size * size), closeTo(expected, 0.04 / size + 0.002));
        });
      }
    }

    test('copyCropSquircle without antialias has hard edges', () {
      final image = solidImage(40, 40, ColorRgb8(10, 200, 90), numChannels: 4);
      final result = copyCropSquircle(image, antialias: false);
      expect(result.map((p) => p.a).toSet(), {0, 255});
    });

    test('copyCropSquircle size and center', () {
      final image = Image(width: 60, height: 40, numChannels: 4);
      for (final p in image) {
        p.setRgba(p.x, p.y, 0, 255);
      }
      final result = copyCropSquircle(image, size: 20, centerX: 45, centerY: 5);
      expect([result.width, result.height], [20, 20]);
      final p = result.getPixel(10, 10);
      expect([p.r, p.g], [45, 5]);
      // Above the image.
      expect(result.getPixel(10, 4).a, 0);
      expect(result.getPixel(10, 5).a, 255);
    });

    test('copyCropSquircle converts a palette', () {
      final image = Image(width: 16, height: 16, withPalette: true)
        ..palette!.setRgb(0, 10, 200, 90);
      final result = copyCropSquircle(image);
      expect(result.hasPalette, isFalse);
      expect(result.getPixel(0, 0).a, 0);
      expect(result.getPixel(8, 8).toList(), [10, 200, 90, 255]);
    });

    test('copyCropSquircle rejects invalid arguments', () {
      final image = Image(width: 8, height: 8);
      expect(() => copyCropSquircle(image, size: 0),
          throwsA(isA<ImageException>()));
      expect(() => copyCropSquircle(image, exponent: 0),
          throwsA(isA<ImageException>()));
    });

    test('copyCropSquircle command', () async {
      final image = decodeTestImage('png/buck_24.png').convert(numChannels: 4);
      final result = await (Command()
            ..image(image)
            ..copyCropSquircle(size: 50, centerX: 80, exponent: 3))
          .getImage();
      testImageEquals(
          result!, copyCropSquircle(image, size: 50, centerX: 80, exponent: 3));
    });
  });
}
