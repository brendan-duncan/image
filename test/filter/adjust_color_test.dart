import 'dart:io';
import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

void main() {
  group('Filter', () {
    test('adjustColor', () {
      final bytes = File('test/_data/png/buck_24.png').readAsBytesSync();
      final i0 = decodePng(bytes)!;
      adjustColor(i0, gamma: 2.2);
      File('$testOutputPath/filter/adjustColor.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(encodePng(i0));

      // adjustColor preserves image dimensions.
      expect(i0.width, equals(decodePng(bytes)!.width));
      expect(i0.height, equals(decodePng(bytes)!.height));
    });

    test('adjustColor with amount=0 leaves the image unchanged', () {
      final src = quadrantImage(16, 16);
      // amount=0 is documented to be a no-op.
      testImageEquals(adjustColor(src.clone(), amount: 0), src);
    });

    test('adjustColor preserves dimensions', () {
      final src = horizontalGradient(20, 10);
      final out = adjustColor(src.clone(), brightness: 1.5);
      expect(out.width, equals(src.width));
      expect(out.height, equals(src.height));
      expect(out.numChannels, equals(src.numChannels));
    });

    test('adjustColor output channels stay within [0, 255] for uint8', () {
      final src = horizontalGradient(32, 8);
      final out = adjustColor(src.clone(), gamma: 2.2, brightness: 1.5);
      for (final p in out) {
        // Channel values for uint8 images must be in [0, 255].
        expect(p.r, inInclusiveRange(0, 255));
        expect(p.g, inInclusiveRange(0, 255));
        expect(p.b, inInclusiveRange(0, 255));
      }
    });

    test('adjustColor brightness=0 produces a black image', () {
      final src = horizontalGradient(16, 8);
      final out = adjustColor(src.clone(), brightness: 0);
      // brightness=0 multiplies every channel by 0 → all black.
      expectSolidColor(out, ColorRgb8(0, 0, 0));
    });

    test('adjustColor contrast=1 (neutral) leaves the image unchanged', () {
      // In adjustColor, contrast is a [0,2] scalar where 1.0 is neutral.
      final src = quadrantImage(16, 16);
      testImageEquals(adjustColor(src.clone(), contrast: 1.0), src);
    });

    test('adjustColor saturation=0 produces a grayscale image', () {
      // saturation=0 should desaturate (push toward gray luma).
      final src = quadrantImage(16, 16);
      final out = adjustColor(src.clone(), saturation: 0);
      for (final p in out) {
        // After full desaturation every pixel should have equal r, g, b.
        expect(p.r, equals(p.g),
            reason: 'r==g at ${p.x},${p.y} after saturation=0');
        expect(p.g, equals(p.b),
            reason: 'g==b at ${p.x},${p.y} after saturation=0');
      }
    });

    test('adjustColor temperature and tint adjust the white balance', () {
      Pixel gray({num? temperature, num? tint, Format format = Format.uint8}) {
        final image = Image(width: 1, height: 1, format: format);
        final v = image.maxChannelValue / 2;
        image.setPixelRgb(0, 0, v, v, v);
        return adjustColor(image, temperature: temperature, tint: tint)
            .getPixel(0, 0);
      }

      for (final format in [Format.uint8, Format.uint16, Format.float32]) {
        final original = gray(format: format);
        for (final amount in [0.3, 1.0, 5.0]) {
          final warm = gray(temperature: amount, format: format);
          expect(warm.r > warm.g && warm.g > warm.b, isTrue);
          final cool = gray(temperature: -amount, format: format);
          expect(cool.r < cool.g && cool.g < cool.b, isTrue);
          final magenta = gray(tint: amount, format: format);
          expect(magenta.r > magenta.g && magenta.r == magenta.b, isTrue);
          final green = gray(tint: -amount, format: format);
          expect(green.r < green.g && green.r == green.b, isTrue);
          for (final p in [warm, cool, magenta, green]) {
            expect(p.luminanceNormalized,
                closeTo(original.luminanceNormalized, 1.5 / 255));
          }
        }
      }
    });

    test('adjustColor temperature is the same with and without a mask', () {
      final src = decodeTestImage('png/buck_24.png');
      final a = adjustColor(src.clone(), temperature: 0.6, tint: -0.2);
      final b = adjustColor(src.clone(),
          temperature: 0.6,
          tint: -0.2,
          mask: solidImage(src.width, src.height, ColorRgb8(255, 255, 255)));
      for (final p in a) {
        final q = b.getPixel(p.x, p.y);
        for (var c = 0; c < 3; ++c) {
          expect(p[c], closeTo(q[c], 1));
        }
      }
    });

    test('adjustColor temperature of 0, or of grayscale, has no effect', () {
      final src = quadrantImage(16, 16);
      testImageEquals(adjustColor(src.clone(), temperature: 0, tint: 0), src);
      final gray = horizontalGradient(16, 16).convert(numChannels: 1);
      testImageEquals(adjustColor(gray.clone(), temperature: 1, tint: 1), gray);
    });

    test('adjustColor command temperature', () async {
      final src = decodeTestImage('png/buck_24.png');
      final result = await (Command()
            ..image(src.clone())
            ..adjustColor(temperature: 0.5, tint: 0.2))
          .getImage();
      testImageEquals(result!, adjustColor(src, temperature: 0.5, tint: 0.2));
    });
  });
}
