import 'dart:io';
import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

// Collect distinct resolved (r,g,b) triples from an image (palette or direct).
Set<String> _distinctColors(Image img) {
  final colors = <String>{};
  for (final p in img) {
    final rp = img.getPixel(p.x, p.y);
    colors.add('${rp.r.round()},${rp.g.round()},${rp.b.round()}');
  }
  return colors;
}

// Mean absolute difference of the r, g and b channels of [a] and [b].
double _meanAbsError(Image a, Image b) {
  var sum = 0.0;
  for (final p in a) {
    final q = b.getPixel(p.x, p.y);
    sum += (p.r - q.r).abs() + (p.g - q.g).abs() + (p.b - q.b).abs();
  }
  return sum / (a.width * a.height * 3);
}

void main() {
  group('Filter', () {
    test('quantize', () {
      final bytes = File('test/_data/png/buck_24.png').readAsBytesSync();

      final i0 = decodePng(bytes)!;
      final q0 = quantize(
        i0,
        numberOfColors: 32,
        method: QuantizeMethod.octree,
      );
      File('$testOutputPath/filter/quantize_octree.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(encodePng(q0));

      final i0_ = decodePng(bytes)!;
      final q0_ = quantize(
        i0_,
        numberOfColors: 32,
        method: QuantizeMethod.octree,
        dither: DitherKernel.floydSteinberg,
      );
      File('$testOutputPath/filter/quantize_octree_dither.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(encodePng(q0_));

      final i1 = decodePng(bytes)!;
      final q1 = quantize(i1, numberOfColors: 32);
      File('$testOutputPath/filter/quantize_neural.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(encodePng(q1));

      final i2 = decodePng(bytes)!;
      final q2 = quantize(
        grayscale(i2),
        numberOfColors: 2,
        dither: DitherKernel.floydSteinberg,
      );
      File('$testOutputPath/filter/quantize_neural_dither.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(encodePng(q2));

      final i3 = decodePng(File('test/_data/png/david.png').readAsBytesSync())!;
      final q3 = quantize(
        i3,
        method: QuantizeMethod.binary,
        dither: DitherKernel.floydSteinberg,
      );
      File('$testOutputPath/filter/quantize_binary.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(encodePng(q3));

      final orig = decodePng(bytes)!;
      final gray = grayscale(orig.clone());
      final david =
          decodePng(File('test/_data/png/david.png').readAsBytesSync())!;
      for (final q in [q0, q0_, q1, q2]) {
        expect(q.width, equals(orig.width));
        expect(q.height, equals(orig.height));
      }
      // The color quantizers use up to, but not more than, 32 colors, and
      // stay close to the original.
      for (final q in [q0, q0_, q1]) {
        expect(_distinctColors(q).length, inInclusiveRange(16, 32));
      }
      expect(_meanAbsError(orig, q0), lessThan(15));
      expect(_meanAbsError(orig, q0_), lessThan(25));
      expect(_meanAbsError(orig, q1), lessThan(15));

      // Two gray levels, dithered to preserve the overall brightness.
      final c2 = _distinctColors(q2);
      expect(c2.length, equals(2));
      for (final p in q2) {
        expect(p.r == p.g && p.g == p.b, isTrue,
            reason: 'gray at ${p.x},${p.y}');
      }
      expect(imageMean(q2), closeTo(imageMean(gray), 8));

      expect(q3.width, equals(david.width));
      expect(q3.height, equals(david.height));
      // Binary: pure black and white, mostly black where the original is dark
      // and mostly white where it is bright.
      expect(_distinctColors(q3), equals({'0,0,0', '255,255,255'}));
      var dark = 0;
      var darkWhite = 0;
      var bright = 0;
      var brightWhite = 0;
      for (final p in q3) {
        final l = david.getPixel(p.x, p.y).luminanceNormalized;
        if (l < 0.15) {
          dark++;
          if (p.r == 255) darkWhite++;
        } else if (l > 0.85) {
          bright++;
          if (p.r == 255) brightWhite++;
        }
      }
      expect(dark, greaterThan(100));
      expect(bright, greaterThan(100));
      expect(darkWhite / dark, lessThan(0.25));
      expect(brightWhite / bright, greaterThan(0.75));
    });

    test('quantize keeps grayscale images gray', () {
      final images = <Image>[];
      for (final format in [Format.uint8, Format.uint16]) {
        for (final numChannels in [1, 2]) {
          final src = Image(
              width: 64, height: 64, format: format, numChannels: numChannels);
          for (final p in src) {
            p
              ..r = p.x / 63 * src.maxChannelValue
              ..a = src.maxChannelValue;
          }
          images.add(src);
        }
      }
      // A palette can be grayscale too.
      images.add(images.first.convert(withPalette: true));

      for (final src in images) {
        for (final method in [
          QuantizeMethod.neuralNet,
          QuantizeMethod.octree
        ]) {
          for (final dither in [
            DitherKernel.none,
            DitherKernel.floydSteinberg
          ]) {
            for (final p in quantize(src, method: method, dither: dither)) {
              final gray = closeTo(p.x / 63 * 255, 8);
              expect([p.r, p.g, p.b], everyElement(gray),
                  reason: '$src $method $dither');
            }
          }
        }
      }
    });

    test('quantize keeps the frame index of grayscale frames', () {
      final anim = Image(width: 4, height: 4, numChannels: 1)..addFrame();
      expect(quantize(anim.frames[1]).frameIndex, equals(1));
    });

    test('quantize preserves dimensions', () {
      final src = quadrantImage(32, 32);
      final result = quantize(src, numberOfColors: 8);
      // Quantization must not resize the image.
      expect(result.width, equals(32));
      expect(result.height, equals(32));
    });

    test('quantize octree uses at most numberOfColors distinct colors', () {
      // The octree result is palette-indexed; at most numberOfColors entries.
      final src = quadrantImage(32, 32);
      const n = 4;
      final result = quantize(
        src,
        numberOfColors: n,
        method: QuantizeMethod.octree,
      );
      final colors = _distinctColors(result);
      expect(colors.length, lessThanOrEqualTo(n),
          reason: 'octree result has ${colors.length} colors, expected <=$n');
    });

    test('quantize neural uses at most numberOfColors distinct colors', () {
      // Neural-net quantizer also limits the palette to numberOfColors.
      final src = quadrantImage(32, 32);
      const n = 4;
      final result = quantize(src, numberOfColors: n);
      final colors = _distinctColors(result);
      expect(colors.length, lessThanOrEqualTo(n),
          reason: 'neural result has ${colors.length} colors, expected <=$n');
    });

    test('quantize solid-color image stays solid after quantization', () {
      // A single-color image has only one color; any quantizer must keep it.
      final color = ColorRgb8(100, 150, 200);
      final src = solidImage(16, 16, color);
      final result = quantize(
        src,
        numberOfColors: 8,
        method: QuantizeMethod.octree,
      );
      // All resolved pixels must be the same color (within rounding).
      final colors = _distinctColors(result);
      expect(colors.length, equals(1),
          reason: 'solid-color image quantized to ${colors.length} colors');
    });
  });
}
