import 'dart:io';
import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

// Expects [out] to be [orig] with the pixels whose green value satisfies
// [invert] inverted, then stretched to the full [0, 255] range.
void _expectSolarized(Image orig, Image out, bool Function(num g) invert) {
  expect(out.width, equals(orig.width));
  expect(out.height, equals(orig.height));
  expect(out.numChannels, equals(orig.numChannels));
  final inverted = orig.clone();
  var count = 0;
  for (final p in inverted) {
    if (invert(p.g)) {
      p.setRgb(255 - p.r, 255 - p.g, 255 - p.b);
      count++;
    }
  }
  // Both inverted and untouched pixels are present.
  expect(count, greaterThan(0));
  expect(count, lessThan(orig.width * orig.height));
  final mM = minMax(inverted);
  final mn = mM[0];
  final mx = mM[1];
  for (final p in out) {
    final q = inverted.getPixel(p.x, p.y);
    for (var c = 0; c < 3; ++c) {
      expect(p[c], closeTo((q[c] - mn) / (mx - mn) * 255, 1),
          reason: 'channel $c at ${p.x},${p.y}');
    }
  }
}

void main() {
  group('Filter', () {
    test('solarize highlights', () {
      final bytes = File('test/_data/png/buck_24.png').readAsBytesSync();
      final i0 = decodePng(bytes)!;
      final orig = i0.clone();
      solarize(i0, threshold: 100);
      File('$testOutputPath/filter/solarize_highlights.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(encodePng(i0));

      _expectSolarized(orig, i0, (g) => g > 100);
    });

    test('solarize shadows', () {
      final bytes = File('test/_data/png/buck_24.png').readAsBytesSync();
      final i0 = decodePng(bytes)!;
      final orig = i0.clone();
      solarize(i0, threshold: 100, mode: SolarizeMode.shadows);
      File('$testOutputPath/filter/solarize_shadows.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(encodePng(i0));

      _expectSolarized(orig, i0, (g) => g < 100);
    });

    test('solarize gives the same colors for any channels, and keeps alpha',
        () {
      for (final mode in SolarizeMode.values) {
        final rgb = Image(width: 4, height: 4);
        final gray = Image(width: 4, height: 4, numChannels: 1);
        final rgba = Image(width: 4, height: 4, numChannels: 4);
        final grayAlpha = Image(width: 4, height: 4, numChannels: 2);
        final palette =
            Image(width: 4, height: 4, numChannels: 2, withPalette: true);
        for (var i = 0; i < 16; ++i) {
          final x = i % 4;
          final y = i ~/ 4;
          final v = 40 + i * 11;
          final a = i * 17;
          rgb.setPixelRgb(x, y, v, v, v);
          gray.setPixelRgb(x, y, v, v, v);
          rgba.setPixelRgba(x, y, v, v, v, a);
          grayAlpha.setPixelRgba(x, y, v, v, v, a);
          palette.palette!.setRgba(i, v, v, v, a);
          palette.setPixelIndex(x, y, i);
        }

        final expected = solarize(rgb, threshold: 128, mode: mode);
        expect([
          for (final p in solarize(gray, threshold: 128, mode: mode)) p.r
        ], [
          for (final p in expected) p.r
        ], reason: '$mode 1 channel');
        for (final image in [rgba, grayAlpha, palette]) {
          final out = solarize(image, threshold: 128, mode: mode);
          for (final p in out) {
            final e = expected.getPixel(p.x, p.y);
            expect([p.r, p.g, p.b, p.a], [e.r, e.g, e.b, (p.y * 4 + p.x) * 17],
                reason: '$mode ${image.numChannels} channels ${p.x},${p.y}');
          }
        }
      }
    });

    test('solarize preserves image dimensions and numChannels', () {
      final src = horizontalGradient(32, 8);
      final out = solarize(src.clone(), threshold: 100);
      expect(out.width, equals(src.width));
      expect(out.height, equals(src.height));
      expect(out.numChannels, equals(src.numChannels));
    });

    test('solarize output channels stay within [0, 255] for uint8', () {
      final src = horizontalGradient(32, 8);
      for (final mode in [SolarizeMode.highlights, SolarizeMode.shadows]) {
        final out = solarize(src.clone(), threshold: 128, mode: mode);
        for (final p in out) {
          expect(p.r, inInclusiveRange(0, 255),
              reason: 'r out of range at ${p.x},${p.y} (mode=$mode)');
          expect(p.g, inInclusiveRange(0, 255),
              reason: 'g out of range at ${p.x},${p.y} (mode=$mode)');
          expect(p.b, inInclusiveRange(0, 255),
              reason: 'b out of range at ${p.x},${p.y} (mode=$mode)');
        }
      }
    });

    test(
        'solarize highlights: solid color below threshold '
        'is unchanged in value', () {
      // A solid gray below threshold (g <= thresholdRange) should NOT be
      // inverted by highlights mode. After the rescale step the values are
      // normalized to the min/max range — but a solid image stays solid.
      // Use a value well below a threshold of 200 (thresholdRange ~200).
      final src = solidImage(8, 8, ColorRgb8(50, 50, 50));
      final out = solarize(src.clone(), threshold: 200);
      // Every output pixel should still be equal to each other (uniform).
      final first = out.getPixel(0, 0);
      for (final p in out) {
        expect(p.r, equals(first.r),
            reason: 'uniform output expected at ${p.x},${p.y}');
        expect(p.g, equals(first.g),
            reason: 'uniform output expected at ${p.x},${p.y}');
        expect(p.b, equals(first.b),
            reason: 'uniform output expected at ${p.x},${p.y}');
      }
    });

    test(
        'solarize highlights: solid color above threshold inverts all channels',
        () {
      // With threshold=10, thresholdRange = round(255 * 10/255) = 10.
      // A solid white image (g=255 > 10) will be inverted to black (0,0,0),
      // then the rescale step finds min==max and returns early → stays 0,0,0.
      // Actually: after inversion the solid image has all values = 0.
      // minMax returns [0,0], mn==mx → rescale is skipped.
      final white = solidImage(8, 8, ColorRgb8(255, 255, 255));
      final out = solarize(white.clone(), threshold: 10);
      // All pixels inverted: 255-255=0; minMax=[0,0]; no rescale.
      expectSolidColor(out, ColorRgb8(0, 0, 0));
    });
  });
}
