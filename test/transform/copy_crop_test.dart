import 'dart:io';
import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

void main() {
  group('Transform', () {
    test('crop with radius', () async {
      final g1 = await decodeGifFile('test/_data/gif/homer.gif');
      final g2 = copyCrop(
        g1!,
        x: 0,
        y: 0,
        width: 500, // this is just the width of the original animation
        height: 375, // this is just the height of the original animation
        radius: 100,
      );
      await encodeGifFile('$testOutputPath/transform/copyCrop_radius.gif', g2);
      await encodePngFile('$testOutputPath/transform/copyCrop_radius.png', g2);
    });

    test('copyCrop', () {
      final bytes = File('test/_data/png/buck_24.png').readAsBytesSync();
      final i0 = PngDecoder().decode(bytes)!;

      final i0_1 = copyCrop(i0, x: 50, y: 50, width: 100, height: 100);
      expect(i0_1.width, equals(100));
      expect(i0_1.height, equals(100));
      expect(i0_1.format, equals(i0.format));
      File('$testOutputPath/transform/copyCrop.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(encodePng(i0_1));

      final i1 = i0.convert(numChannels: 4);
      final i0_2 = copyCrop(
        i1,
        x: 50,
        y: 50,
        width: 100,
        height: 100,
        radius: 20,
      );
      expect(i0_2.width, equals(100));
      expect(i0_2.height, equals(100));
      expect(i0_2.format, equals(i0.format));
      File('$testOutputPath/transform/copyCrop_rounded.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(encodePng(i0_2));
    });

    // Result dimensions exactly match the requested crop size.
    test('copyCrop result has the requested dimensions', () {
      final src = solidImage(64, 64, ColorRgb8(100, 150, 200));
      final result = copyCrop(src, x: 10, y: 10, width: 30, height: 20);
      expect(result.width, equals(30));
      expect(result.height, equals(20));
    });

    // copyCrop does not mutate the source image.
    test('copyCrop does not mutate the source', () {
      final src = horizontalGradient(64, 32);
      final orig = src.clone();
      copyCrop(src, x: 0, y: 0, width: 32, height: 16);
      testImageEquals(src, orig);
    });

    // Pixel (i,j) of the crop must equal source pixel (x+i, y+j).
    test('copyCrop pixel values match source at the crop offset', () {
      // Use a horizontal gradient so every column has a distinct value.
      final src = horizontalGradient(64, 32);
      const cropX = 8;
      const cropY = 4;
      const cropW = 20;
      const cropH = 10;
      final result =
          copyCrop(src, x: cropX, y: cropY, width: cropW, height: cropH);

      for (var j = 0; j < cropH; j++) {
        for (var i = 0; i < cropW; i++) {
          final sp = src.getPixel(cropX + i, cropY + j);
          final dp = result.getPixel(i, j);
          expect(dp.r, equals(sp.r),
              reason: 'pixel ($i,$j) red: crop vs '
                  'source(${cropX + i},${cropY + j})');
        }
      }
    });

    // Cropping the full image returns an image pixel-equal to the source.
    test('copyCrop of the full image equals the source', () {
      final src = quadrantImage(16, 16);
      final result = copyCrop(src, x: 0, y: 0, width: 16, height: 16);
      testImageEquals(result, src);
    });

    // Cropping a solid-color image still yields a solid-color image.
    test('copyCrop of solid image preserves color', () {
      final src = solidImage(32, 32, ColorRgb8(255, 128, 0));
      final result = copyCrop(src, x: 5, y: 5, width: 10, height: 10);
      expectSolidColor(result, ColorRgb8(255, 128, 0));
    });

    test('copyCrop keeps duration of every animation frame', () {
      final animation = Image(width: 8, height: 8, frameDuration: 80)
        ..addFrame(Image(width: 8, height: 8, frameDuration: 90))
        ..addFrame(Image(width: 8, height: 8, frameDuration: 70));

      final cropped = copyCrop(animation, x: 2, y: 2, width: 4, height: 4);
      final rounded =
          copyCrop(animation, x: 2, y: 2, width: 4, height: 4, radius: 2);

      expect(cropped.frames.map((frame) => frame.frameDuration), [80, 90, 70]);
      expect(rounded.frames.map((frame) => frame.frameDuration), [80, 90, 70]);
    });

    test('copyCrop keeps palette of every animation frame', () {
      final animation = Image(width: 8, height: 8, withPalette: true)
        ..palette!.setRgb(1, 255, 0, 0)
        ..addFrame(Image(width: 8, height: 8, withPalette: true)
          ..palette!.setRgb(1, 0, 0, 255));

      for (final frame in animation.frames) {
        for (final pixel in frame) {
          pixel.index = 1;
        }
      }

      final cropped = copyCrop(animation, x: 2, y: 2, width: 4, height: 4);
      final first = cropped.frames[0].getPixel(1, 1);
      final second = cropped.frames[1].getPixel(1, 1);

      expect([first.r, first.g, first.b], [255, 0, 0]);
      expect([second.r, second.g, second.b], [0, 0, 255]);
    });

    for (final name in [
      'gif/lighthouse.gif',
      'gif/palette_remap.gif',
      'gif/anim_palette.gif',
      'webp/animated_lossy.webp',
      'png/apng/test_apng1.png',
    ]) {
      test('copyCrop keeps duration and pixels of every frame of $name', () {
        final animation = decodeTestImage(name);
        final cropped =
            copyCrop(animation, x: 20, y: 10, width: 60, height: 40);

        expect(cropped.numFrames, animation.numFrames);
        expect(cropped.frames.map((frame) => frame.frameDuration),
            animation.frames.map((frame) => frame.frameDuration));
        expect(
            differingPixels(cropped, animation, offsetX: 20, offsetY: 10), 0);
      });
    }

    for (final name in ['gif/lighthouse.gif', 'gif/anim_palette.gif']) {
      test('copyCrop with radius keeps every frame of $name', () {
        final animation = decodeTestImage(name);
        final cropped =
            copyCrop(animation, x: 20, y: 10, width: 60, height: 40, radius: 6);
        final inner = copyCrop(cropped, x: 10, y: 10, width: 40, height: 20);

        expect(cropped.frames.map((frame) => frame.frameDuration),
            animation.frames.map((frame) => frame.frameDuration));
        expect(cropped.frames.map((frame) => frame.numChannels),
            animation.frames.map((frame) => frame.numChannels));
        expect(differingPixels(inner, animation, offsetX: 30, offsetY: 20), 0);
      });
    }

    for (final (format, colors) in [
      (Format.uint1, 2),
      (Format.uint2, 4),
      (Format.uint4, 16),
    ]) {
      test('copyCrop keeps the indexes of a ${format.name} palette image', () {
        // Red differs from the index, so a crop that writes the color into
        // the index changes it
        final palette = PaletteUint8(colors, 3);
        for (var index = 0; index < colors; index++) {
          palette.setRgb(index, colors - 1 - index, 0, 0);
        }
        final source =
            Image(width: 20, height: 3, format: format, palette: palette);
        for (final pixel in source) {
          pixel.index = (pixel.x + pixel.y) % colors;
        }

        final cropped = copyCrop(source, x: 3, y: 1, width: 13, height: 2);

        expect([
          for (final pixel in cropped) pixel.index
        ], [
          for (final pixel in cropped)
            source.getPixelIndex(pixel.x + 3, pixel.y + 1),
        ]);
      });
    }

    test('copyCrop of a 1 bit image with a one color palette', () {
      // Issue #673
      final palette = PaletteUint8(1, 3)..setRgb(0, 255, 255, 0);
      final source =
          Image(width: 16, height: 4, format: Format.uint1, palette: palette);

      final cropped = copyCrop(source, x: 3, y: 1, width: 10, height: 2);

      expectSolidColor(cropped, ColorRgb8(255, 255, 0));
    });

    for (final name in [
      'png/basn3p01.png',
      'png/basn3p02.png',
      'png/basn3p04.png',
      'png/tm3n3p02.png',
      'png/tbbn0g04.png',
    ]) {
      test('copyCrop keeps the pixels of low bit depth palette image $name',
          () {
        final source = decodeTestImage(name);
        expect(source.hasPalette, isTrue);

        final cropped = copyCrop(source, x: 3, y: 5, width: 20, height: 17);

        expect(differingPixels(cropped, source, offsetX: 3, offsetY: 5), 0);
      });
    }

    test('copyCrop keeps durations of gif/lighthouse.gif after encodeGif', () {
      final animation = decodeTestImage('gif/lighthouse.gif');
      final cropped = copyCrop(animation, x: 20, y: 10, width: 60, height: 40);
      final decoded = decodeGif(encodeGif(cropped))!;

      expect(decoded.frames.map((frame) => frame.frameDuration),
          animation.frames.map((frame) => frame.frameDuration));
    });
  });
}
