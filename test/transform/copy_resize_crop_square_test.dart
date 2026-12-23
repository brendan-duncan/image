import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

void main() {
  group('Transform', () {
    test('rounded square crop preserves palette colors and alpha', () {
      final source =
          Image(width: 12, height: 8, numChannels: 4, withPalette: true);
      source.palette!.setRgba(1, 42, 100, 200, 180);
      for (final pixel in source) {
        pixel.index = 1;
      }

      final cropped = copyResizeCropSquare(source, size: 16, radius: 8);

      final center = cropped.getPixel(8, 8);
      expect([center.r, center.g, center.b, center.a], [42, 100, 200, 180]);
      expect(cropped.getPixel(0, 0).a, 0);
      expect(source.hasPalette, isTrue);
    });

    test('copyResizeCropSquare', () async {
      final i0 = await (Command()
            ..decodePngFile('test/_data/png/buck_24.png')
            ..copyResizeCropSquare(size: 64)
            ..writeToFile(
              '$testOutputPath/transform/copyResizeCropSquare.png',
            ))
          .getImage();
      expect(i0, isNotNull);
      expect(i0!.width, equals(64));
      expect(i0.height, equals(64));

      await (Command()
            ..createImage(width: 64, height: 64)
            ..fill(color: ColorRgb8(255, 255, 255))
            ..compositeImage(
              Command()
                ..decodePngFile('test/_data/png/buck_24.png')
                ..convert(numChannels: 4)
                ..copyResizeCropSquare(size: 64, radius: 20),
            )
            ..writeToFile(
              '$testOutputPath/transform/copyResizeCropSquare_rounded.png',
            ))
          .execute();

      await (Command()
            ..decodePngFile('test/_data/png/buck_24.png')
            ..convert(numChannels: 4)
            ..copyResizeCropSquare(size: 300, radius: 20)
            ..writeToFile(
              '$testOutputPath/transform/copyResizeCropSquare_rounded_alpha.png',
            ))
          .execute();
    });

    // Issue #600: non-nearest interpolation ignored the crop offset, so the
    // interpolated result was sampled from a corner instead of the center.
    test('copyResizeCropSquare centers the interpolated crop', () {
      // Tall image: top third red, middle third green, bottom third blue.
      final tall = Image(width: 100, height: 300);
      for (final p in tall) {
        p.setRgb(p.y < 100 ? 255 : 0, p.y >= 100 && p.y < 200 ? 255 : 0,
            p.y >= 200 ? 255 : 0);
      }
      for (final interp in [Interpolation.nearest, Interpolation.cubic]) {
        final c = copyResizeCropSquare(tall, size: 100, interpolation: interp)
            .getPixel(50, 50);
        expect(c.r, equals(0), reason: 'tall crop center, $interp');
        expect(c.g, equals(255), reason: 'tall crop center, $interp');
      }

      // Wide image: left third red, middle third green, right third blue.
      final wide = Image(width: 300, height: 100);
      for (final p in wide) {
        p.setRgb(p.x < 100 ? 255 : 0, p.x >= 100 && p.x < 200 ? 255 : 0,
            p.x >= 200 ? 255 : 0);
      }
      for (final interp in [Interpolation.nearest, Interpolation.cubic]) {
        final c = copyResizeCropSquare(wide, size: 100, interpolation: interp)
            .getPixel(50, 50);
        expect(c.r, equals(0), reason: 'wide crop center, $interp');
        expect(c.g, equals(255), reason: 'wide crop center, $interp');
      }
    });

    test('copyResizeCropSquare of frames with different sizes', () {
      // Each frame has a green square in the center, between red sides.
      Image frame(int width, int height) {
        final image = Image(width: width, height: height, numChannels: 4);
        final size = width < height ? width : height;
        final x0 = (width - size) ~/ 2;
        final y0 = (height - size) ~/ 2;
        for (final p in image) {
          final inside =
              p.x >= x0 && p.x < x0 + size && p.y >= y0 && p.y < y0 + size;
          p.setRgba(inside ? 0 : 255, inside ? 255 : 0, 0, 255);
        }
        // Mark the bottom right corner of the square.
        fillRect(image,
            x1: x0 + size ~/ 2,
            y1: y0 + size ~/ 2,
            x2: x0 + size - 1,
            y2: y0 + size - 1,
            color: ColorRgb8(0, 0, 255));
        return image;
      }

      const sizes = [(16, 16), (48, 48), (32, 16), (16, 64), (8, 8)];
      for (final order in [sizes, sizes.reversed]) {
        for (final interpolation in Interpolation.values) {
          for (final radius in [0, 4]) {
            final frames = [for (final (w, h) in order) frame(w, h)];
            final src = Image.from(frames.first);
            frames.skip(1).forEach(src.addFrame);

            Image crop(Image image) => copyResizeCropSquare(image,
                size: 24, interpolation: interpolation, radius: radius);
            final result = crop(src);
            expect(result.numFrames, frames.length);
            for (var i = 0; i < frames.length; ++i) {
              final reason = '$interpolation radius $radius frame $i';
              // The same as cropping the frame on its own.
              testImageEquals(result.frames[i], crop(frames[i]));
              expect(result.frames[i].width, 24, reason: reason);
              expect(result.frames[i].getPixel(6, 6).g, closeTo(255, 8),
                  reason: reason);
              expect(result.frames[i].getPixel(18, 18).b, closeTo(255, 8),
                  reason: reason);
            }
          }
        }
      }
    });

    // A non-zero radius on a non-square source must still produce a square
    // output of the requested size.
    test('copyResizeCropSquare with a radius on a non-square image', () {
      for (final src in [
        Image(width: 120, height: 300),
        Image(width: 300, height: 120),
      ]) {
        for (final interp in [Interpolation.nearest, Interpolation.linear]) {
          final out = copyResizeCropSquare(src,
              size: 64, radius: 16, antialias: true, interpolation: interp);
          expect(out.width, equals(64));
          expect(out.height, equals(64));
        }
      }
    });
  });
}
