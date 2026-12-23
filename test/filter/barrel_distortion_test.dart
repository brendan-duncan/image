import 'dart:io';

import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

// Coordinates as colors, which shows where each pixel came from.
Image _coordinates(int width, int height, {int numChannels = 4}) {
  final image = Image(
      width: width,
      height: height,
      numChannels: numChannels,
      format: Format.float32);
  for (final p in image) {
    p.setRgba(p.x, p.y, 1, 1);
  }
  return image;
}

void main() {
  group('Filter', () {
    test('barrelDistortion', () {
      final image = decodeTestImage('png/buck_24.png');
      final result = barrelDistortion(image,
          k1: 0.5, zoom: 1.2, interpolation: Interpolation.cubic);
      File('$testOutputPath/filter/barrelDistortion.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(encodePng(result));
      expect(identical(result, image), isTrue);
    });

    for (final (k1, k2, zoom) in [
      (0.3, 0.0, 1.0),
      (-0.3, 0.0, 1.0),
      (-0.4, 0.5, 1.0),
      (0.3, 0.1, 1.4)
    ]) {
      test('barrelDistortion samples k1 $k1 k2 $k2 zoom $zoom', () {
        final image = barrelDistortion(_coordinates(41, 31),
            k1: k1, k2: k2, zoom: zoom, interpolation: Interpolation.linear);
        var inside = 0;
        for (final p in image) {
          final dx = p.x - 20;
          final dy = p.y - 15;
          final r2 = (dx * dx + dy * dy) / ((41 * 41 + 31 * 31) / 4);
          final scale = (1 + k1 * r2 + k2 * r2 * r2) / zoom;
          final x = 20 + dx * scale;
          final y = 15 + dy * scale;
          if (x < -0.5 || y < -0.5 || x > 40.5 || y > 30.5) {
            expect(p.toList(), [0, 0, 0, 0]);
          } else if (x >= 0 && y >= 0 && x < 40 && y < 30) {
            ++inside;
            expect(p.r, closeTo(x, 1e-3));
            expect(p.g, closeTo(y, 1e-3));
            expect(p.a, closeTo(1, 1e-6));
          }
        }
        expect(inside, greaterThan(500));
      });
    }

    test('barrelDistortion is symmetrical', () {
      for (final interpolation in Interpolation.values) {
        final image = Image(width: 20, height: 16, numChannels: 4);
        for (final p in image) {
          final v = (p.x - 9.5).abs() * 10 + (p.y - 7.5).abs() * 7;
          p.setRgba(v, v, v, 255);
        }
        barrelDistortion(image, k1: 0.4, interpolation: interpolation);
        for (final p in image) {
          expect(p.r, closeTo(image.getPixel(19 - p.x, 15 - p.y).r, 3),
              reason: '$interpolation at ${p.x},${p.y}');
        }
      }
    });

    test('barrelDistortion with no distortion leaves the image unchanged', () {
      final image = decodeTestImage('png/buck_24.png');
      for (final interpolation in Interpolation.values) {
        testImageEquals(
            barrelDistortion(image.clone(),
                k1: 0, interpolation: interpolation),
            image);
      }
    });

    test('barrelDistortion zoom of 1 + k1 + k2 leaves no empty pixels', () {
      final image = solidImage(40, 30, ColorRgb8(10, 200, 90), numChannels: 4);
      expectSolidColor(
          barrelDistortion(image.clone(),
              k1: 0.4, k2: 0.1, zoom: 1.5, interpolation: Interpolation.linear),
          image.getPixel(0, 0));
      expect(barrelDistortion(image, k1: 0.5).getPixel(0, 0).a, 0);
    });

    test('barrelDistortion mask, palette and linearBlend', () {
      final image = decodeTestImage('png/buck_24.png');
      testImageEquals(
          barrelDistortion(image.clone(),
              k1: 0.5,
              mask: solidImage(image.width, image.height, ColorRgb8(0, 0, 0))),
          image);

      final indexed = Image(width: 16, height: 16, withPalette: true)
        ..palette!.setRgb(0, 10, 200, 90);
      final result = barrelDistortion(indexed);
      expect(result.hasPalette, isFalse);
      expect(result.getPixel(8, 8).toList(), [10, 200, 90]);
      expect(result.getPixel(0, 0).toList(), [0, 0, 0]);

      final solid = solidImage(16, 16, ColorRgb8(10, 200, 90));
      expectSolidColor(
          barrelDistortion(solid,
              k1: -0.2, interpolation: Interpolation.linear, linearBlend: true),
          ColorRgb8(10, 200, 90));
    });

    test('barrelDistortion command', () async {
      final image = decodeTestImage('png/buck_24.png');
      final result = await (Command()
            ..image(image.clone())
            ..barrelDistortion(k1: -0.3, k2: 0.1, zoom: 0.9, centerX: 100))
          .getImage();
      testImageEquals(result!,
          barrelDistortion(image, k1: -0.3, k2: 0.1, zoom: 0.9, centerX: 100));
    });
  });
}
