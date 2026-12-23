import 'dart:io';
import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

void main() {
  group('Filter', () {
    test('contrast', () {
      final bytes = File('test/_data/png/buck_24.png').readAsBytesSync();
      final i0 = decodePng(bytes)!;
      final orig = i0.clone();
      contrast(i0, contrast: 150);
      File('$testOutputPath/filter/contrast.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(encodePng(i0));

      expect(i0.width, equals(orig.width));
      expect(i0.height, equals(orig.height));
      expect(i0.numChannels, equals(orig.numChannels));

      // contrast 150 scales the distance from mid-gray by 1.5^2 = 2.25:
      // out = ((v / 255 - 0.5) * 2.25 + 0.5) * 255, clamped and truncated.
      int expected(num v) =>
          (((v / 255 - 0.5) * 2.25 + 0.5) * 255).clamp(0, 255).toInt();
      var moved = 0;
      for (final p in i0) {
        final o = orig.getPixel(p.x, p.y);
        final at = 'at ${p.x},${p.y}';
        for (var c = 0; c < 3; ++c) {
          final v = o[c];
          final out = p[c];
          expect(out, equals(expected(v)), reason: 'channel $c $at');
          // Values move away from the middle, never toward it.
          if (v < 127) {
            expect(out, lessThanOrEqualTo(v), reason: 'channel $c $at');
          } else if (v > 128) {
            expect(out, greaterThanOrEqualTo(v), reason: 'channel $c $at');
          }
          if (out != v) {
            moved++;
          }
        }
      }
      expect(moved, greaterThan(i0.width * i0.height * 3 * 0.9));
      expect(imageVariance(i0), greaterThan(imageVariance(orig) * 1.5));
    });

    test('contrast=100 is a no-op', () {
      // The source short-circuits when contrast == 100.
      final src = quadrantImage(16, 16);
      testImageEquals(contrast(src.clone(), contrast: 100), src);
    });

    test('contrast preserves image dimensions and numChannels', () {
      final src = horizontalGradient(32, 8);
      final out = contrast(src.clone(), contrast: 150);
      expect(out.width, equals(src.width));
      expect(out.height, equals(src.height));
      expect(out.numChannels, equals(src.numChannels));
    });

    test('contrast output channels stay within [0, 255] for uint8', () {
      final src = horizontalGradient(32, 8);
      // Test both low and high contrast values.
      for (final c in [50, 100, 150, 200]) {
        final out = contrast(src.clone(), contrast: c);
        for (final p in out) {
          expect(p.r, inInclusiveRange(0, 255),
              reason: 'r out of range at ${p.x},${p.y} (contrast=$c)');
          expect(p.g, inInclusiveRange(0, 255),
              reason: 'g out of range at ${p.x},${p.y} (contrast=$c)');
          expect(p.b, inInclusiveRange(0, 255),
              reason: 'b out of range at ${p.x},${p.y} (contrast=$c)');
        }
      }
    });

    test('contrast>100 increases variance relative to original', () {
      // Higher contrast should push values away from center, increasing spread.
      final src = horizontalGradient(64, 8);
      final varBefore = imageVariance(src);
      final out = contrast(src.clone(), contrast: 200);
      final varAfter = imageVariance(out);
      expect(varAfter, greaterThanOrEqualTo(varBefore),
          reason: 'contrast>100 should increase or maintain variance');
    });

    test('contrast with all-zero mask leaves image unchanged', () {
      final src = horizontalGradient(32, 8);
      final result = contrast(
        src.clone(),
        contrast: 200,
        mask: solidImage(32, 8, ColorRgb8(0, 0, 0)),
      );
      testImageEquals(result, src);
    });

    test('contrast is the same with a full mask as without a mask', () {
      final mask = solidImage(16, 16, ColorRgb8(255, 255, 255));
      for (final mode in ContrastMode.values) {
        for (var nc = 1; nc <= 4; ++nc) {
          final src = Image(width: 16, height: 16, numChannels: nc);
          for (final p in src) {
            final v = p.y * 16 + p.x;
            p.setRgba(v, 255 - v, v ~/ 2, v);
          }
          testImageEquals(contrast(src.clone(), contrast: 150, mode: mode),
              contrast(src.clone(), contrast: 150, mode: mode, mask: mask));
        }
      }
    });

    test('every format gets the same curve as uint8', () {
      // contrast 150 scales the distance from mid-gray by 1.5^2 = 2.25
      for (final format in Format.values) {
        final image = Image(width: 3, height: 1, format: format);
        final max = image.maxChannelValue;
        for (var x = 0; x < 3; ++x) {
          final v = max * (x + 1) / 4;
          final value = image.formatType == FormatType.float ? v : v.round();
          image.setPixelRgb(x, 0, value, value, value);
        }
        final before = [for (final p in image) p.r / max];

        final out = contrast(image, contrast: 150);

        for (var x = 0; x < 3; ++x) {
          final expected = ((before[x] - 0.5) * 2.25 + 0.5).clamp(0, 1);
          // 1 bit images only have black and white.
          expect(out.getPixel(x, 0).r / max,
              closeTo(expected, format == Format.uint1 ? 0.5 : 1 / max + 0.01),
              reason: '$format');
        }
      }
    });
  });
}
