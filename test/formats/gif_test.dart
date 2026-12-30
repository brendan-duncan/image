import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

void main() {
  group('Format', () {
    group('gif', () {
      for (final quantizerType in QuantizerType.values) {
        test('transparent pixels of an RGBA image (${quantizerType.name})', () {
          // Two frames: the transparency is kept in all of them.
          final image = Image(width: 40, height: 40, numChannels: 4);
          for (final p in image) {
            p.setRgba(p.x * 6, p.y * 6, p.x * p.y % 256, p.x < 10 ? 0 : 255);
          }
          image.addFrame(Image.from(image, noAnimation: true));

          final gif = GifEncoder(quantizerType: quantizerType).encode(image);
          final decoded = decodeGif(gif)!;

          expect(decoded.numFrames, equals(2));
          for (final frame in decoded.frames) {
            for (final p in frame) {
              expect(p.a == 0, equals(p.x < 10), reason: '${p.x},${p.y}');
            }
          }
        });
      }

      test('encode non-uint8 images', () {
        for (final format in [Format.uint16, Format.float32]) {
          for (final numChannels in [1, 3, 4]) {
            final src = Image(
                width: 4, height: 4, numChannels: numChannels, format: format);
            for (final p in src) {
              // Solid color, so the quantized result is exact.
              for (var c = 0; c < numChannels; ++c) {
                p[c] = src.maxChannelValue * (c + 1) / (numChannels + 1);
              }
            }
            final decoded = decodeGif(encodeGif(src))!;
            expect(decoded.width, equals(4), reason: '$format $numChannels');
            expect(decoded.height, equals(4), reason: '$format $numChannels');
            final expected = src.convert(format: Format.uint8);
            final a = decoded.getPixel(2, 2);
            final e = expected.getPixel(2, 2);
            expect((a.r - e.r).abs(), lessThanOrEqualTo(8),
                reason: '$format $numChannels');
          }
        }
      });

      test('no color table', () {
        // 3x1 GIF89a with neither a global nor a local color table, which
        // the spec allows. The pixel indices are 0, 1 and 2.
        final bytes = Uint8List.fromList([
          0x47, 0x49, 0x46, 0x38, 0x39, 0x61, // GIF89a
          0x03, 0x00, 0x01, 0x00, // 3x1
          0x00, 0x00, 0x00, // no global color table
          0x21, 0xf9, 0x04, 0x04, 0x0a, 0x00, 0x00, 0x00, // graphics control
          0x2c, 0x00, 0x00, 0x00, 0x00, 0x03, 0x00, 0x01, 0x00,
          0x00, // no local color table
          0x02, 0x02, 0x44, 0x54, 0x00, // LZW data
          0x3b, // trailer
        ]);
        final image = decodeGif(bytes)!;
        expect(image.width, equals(3));
        expect(image.height, equals(1));
        // Decoded with the default grayscale palette.
        expect(image.getPixel(0, 0).r, equals(0));
        expect(image.getPixel(1, 0).r, equals(85));
        expect(image.getPixel(2, 0).r, equals(170));
      });

      test('no color table uses the transparency of each frame', () {
        // 3x1 frames with the pixel indices 0, 1 and 2.
        const frame = [
          0x2c, 0x00, 0x00, 0x00, 0x00, 0x03, 0x00, 0x01, 0x00, 0x00, //
          0x02, 0x02, 0x44, 0x54, 0x00,
        ];
        const comment = [0x21, 0xfe, 0x01, 0x41, 0x00];
        List<int> control(int flags) =>
            [0x21, 0xf9, 0x04, flags, 0x0a, 0x00, 0x01, 0x00];

        // A comment can separate the graphics control from its frame.
        for (final separator in [<int>[], comment]) {
          for (final transparentFrame in [0, 1]) {
            final bytes = Uint8List.fromList([
              0x47, 0x49, 0x46, 0x38, 0x39, 0x61, // GIF89a
              0x03, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00,
              for (var i = 0; i < 2; ++i) ...[
                ...control(i == transparentFrame ? 1 : 0),
                ...separator,
                ...frame,
              ],
              0x3b,
            ]);
            for (var i = 0; i < 2; ++i) {
              final image = GifDecoder().decode(bytes, frame: i)!;
              expect([for (final p in image) p.a],
                  equals([255, if (i == transparentFrame) 0 else 255, 255]),
                  reason: 'frame $i, transparent frame $transparentFrame');
            }
          }
        }
      });

      test('bounce', () async {
        final g1 = await decodeGifFile('test/_data/gif/bounce.gif');
        expect(g1, isNotNull);
        expect(g1!.width, equals(512));
        expect(g1.height, equals(720));
        expect(g1.numFrames, equals(60));
        expect(g1.loopCount, equals(0));
        expect(g1.hasPalette, isTrue);
        for (final frame in g1.frames) {
          expect(frame.frameDuration, equals(30));
        }
        // The corner is transparent background and the ball is white.
        expect(g1.getPixel(0, 0).a, equals(0));
        expect(g1.getPixel(256, 360), equals([254, 254, 254, 255]));
        // The ball moves, so the frames must not all be the same.
        expect(imagesAreEqual(g1.frames[0], g1.frames[30]), isFalse);

        await encodeGifFile('$testOutputPath/gif/bounce.gif', g1);
        for (final frame in g1.frames) {
          File('$testOutputPath/gif/bounce_${frame.frameIndex}.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(encodePng(frame, singleFrame: true));
        }

        _expectGifRoundTrip(
          g1,
          (await decodeGifFile('$testOutputPath/gif/bounce.gif'))!,
        );
        final png = (await decodePngFile('$testOutputPath/gif/bounce_7.png'))!;
        expect(imagesAreEqual(png, g1.frames[7]), isTrue);
      });

      test('animated', () async {
        final g1 = await decodeGifFile('test/_data/gif/animated.gif');
        expect(g1, isNotNull);
        expect(g1!.width, equals(76));
        expect(g1.height, equals(76));
        expect(g1.numFrames, equals(8));
        expect(g1.loopCount, equals(0));
        for (final frame in g1.frames) {
          expect(frame.frameDuration, equals(40));
        }
        // Each frame differs from the one before it.
        for (var i = 1; i < g1.numFrames; ++i) {
          expect(imagesAreEqual(g1.frames[i - 1], g1.frames[i]), isFalse,
              reason: 'frame $i');
        }

        await encodeGifFile('$testOutputPath/gif/animated.gif', g1);
        for (final frame in g1.frames) {
          File('$testOutputPath/gif/animated_${frame.frameIndex}.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(encodePng(frame, singleFrame: true));
        }

        _expectGifRoundTrip(
          g1,
          (await decodeGifFile('$testOutputPath/gif/animated.gif'))!,
        );
        final png =
            (await decodePngFile('$testOutputPath/gif/animated_3.png'))!;
        expect(imagesAreEqual(png, g1.frames[3]), isTrue);
      });

      test('anim_palette', () async {
        final g1 = await decodeGifFile('test/_data/gif/anim_palette.gif');
        await encodeGifFile('$testOutputPath/gif/anim_palette.gif', g1!);
      });

      test('hand_anim', () async {
        final g1 = await decodeGifFile('test/_data/gif/hand_anim.gif');
        await encodeGifFile('$testOutputPath/gif/hand_anim.gif', g1!);
      });

      test('hand_anim resize', () async {
        final g1 = await decodeGifFile('test/_data/gif/hand_anim.gif');
        final g2 = copyResize(
          g1!,
          width: g1.width ~/ 2,
          height: g1.height ~/ 2,
        );
        for (var f in g2.frames) {
          final p1 = g1.frames[f.frameIndex].getPixel(0, 0);
          final p2 = f.getPixel(0, 0);
          expect(p1, equals(p2));
          final g3 = encodeGif(f, singleFrame: true);
          File('$testOutputPath/gif/hand_${f.frameIndex}.gif')
            ..createSync(recursive: true)
            ..writeAsBytesSync(g3);
        }
        await encodeGifFile('$testOutputPath/gif/hand_anim_resize.gif', g2);
      });

      test('transparencyAnim', () async {
        final g1 = await decodePngFile('test/_data/png/g1.png');
        final g2 = await decodePngFile('test/_data/png/g2.png');
        final g3 = await decodePngFile('test/_data/png/g3.png');
        g1!.addFrame(g2);
        g1.addFrame(g3);
        await encodeGifFile('$testOutputPath/gif/transparencyAnim.gif', g1);
      });

      test('cmd', () async {
        await (Command()
              ..decodeGifFile('test/_data/gif/cars.gif')
              ..copyResize(width: 64)
              ..encodeGifFile('$testOutputPath/gif/cars_cmd.gif'))
            .execute();
      });

      test('convert animated', () async {
        final anim = await decodeGifFile('test/_data/gif/cars.gif');
        final rgba8 = anim!.convert(
          format: Format.uint8,
          numChannels: 4,
          alpha: 255,
        );
        expect(rgba8.numFrames, equals(anim.numFrames));
        for (final frame in rgba8.frames) {
          await encodePngFile(
            '$testOutputPath/gif/cars_${frame.frameIndex}.png',
            frame,
            singleFrame: true,
          );
        }
        await encodePngFile('$testOutputPath/gif/cars.png', rgba8);
      });

      final dir = Directory('test/_data/gif');
      final files = dir.listSync();
      for (var f in files.whereType<File>()) {
        if (!f.path.endsWith('.gif')) {
          continue;
        }

        final name = f.uri.pathSegments.last;
        test(name, () {
          final bytes = f.readAsBytesSync();
          final anim = GifDecoder().decode(bytes);
          expect(anim, isNotNull);

          if (anim != null) {
            final gif = encodeGif(anim);
            if (anim.length > 1) {
              File('$testOutputPath/gif/${name}_anim.gif')
                ..createSync(recursive: true)
                ..writeAsBytesSync(gif);
            }

            for (var frame in anim.frames) {
              final gif = encodeGif(frame, singleFrame: true);
              File('$testOutputPath/gif/${name}_${frame.frameIndex}.gif')
                ..createSync(recursive: true)
                ..writeAsBytesSync(gif);
            }

            final a2 = decodeGif(gif)!;
            expect(a2, isNotNull);
            expect(a2.length, equals(anim.length));
            expect(a2.width, equals(anim.width));
            expect(a2.height, equals(anim.height));
            for (var frame in anim.frames) {
              final i2 = a2.frames[frame.frameIndex];
              for (final p in frame) {
                final p2 = i2.getPixel(p.x, p.y);
                expect(p, equals(p2));
              }
            }
          }
        });
      }

      test('encodeAnimation', () {
        final anim = Image(width: 480, height: 120)..loopCount = 10;
        for (var i = 0; i < 10; i++) {
          final image = i == 0 ? anim : anim.addFrame();
          drawString(image, i.toString(), font: arial48, x: 100, y: 60);
        }

        final gif = encodeGif(anim);
        File('$testOutputPath/gif/encodeAnimation.gif')
          ..createSync(recursive: true)
          ..writeAsBytesSync(gif);

        final anim2 = GifDecoder().decode(gif)!;
        expect(anim2.numFrames, equals(10));
        expect(anim2.loopCount, equals(10));
      });

      test('encodeAnimation with variable FPS', () {
        final anim = Image(width: 480, height: 120);
        for (var i = 1; i <= 3; i++) {
          final image = i == 1 ? anim : anim.addFrame()
            ..frameDuration = i * 1000;
          drawString(
            image,
            'This frame is $i second(s) long',
            font: arial24,
            x: 50,
            y: 50,
          );
        }

        const name = 'encodeAnimation_variable_fps';
        final gif = encodeGif(anim);
        File('$testOutputPath/gif/$name.gif')
          ..createSync(recursive: true)
          ..writeAsBytesSync(gif);

        final anim2 = GifDecoder().decode(gif)!;
        expect(anim2.numFrames, equals(3));
        expect(anim2.loopCount, equals(0));
        expect(anim2.frames[0].frameDuration, equals(1000));
        expect(anim2.frames[1].frameDuration, equals(2000));
        expect(anim2.frames[2].frameDuration, equals(3000));
      });

      test('encode_small_gif', () {
        final image = decodeGif(
          File('test/_data/gif/buck_24.gif').readAsBytesSync(),
        )!;
        final resized = copyResize(image, width: 16, height: 16);
        final gif = encodeGif(resized);
        File('$testOutputPath/gif/encode_small_gif.gif')
          ..createSync(recursive: true)
          ..writeAsBytesSync(gif);

        // The thumbnail keeps the overall tone of the source and real detail.
        expect(imageMean(resized), closeTo(imageMean(image), 10));
        final colors = {for (final p in resized) '${p.r},${p.g},${p.b}'};
        expect(colors.length, greaterThan(32));

        // The resized image is paletted, so the GIF holds it exactly.
        final decoded = decodeGif(gif)!;
        expect(decoded.numFrames, equals(1));
        expect(decoded.width, equals(16));
        expect(decoded.height, equals(16));
        expect(imagesAreEqual(decoded, resized), isTrue);
      });

      test('encode grayscale images', () {
        for (final format in [Format.uint8, Format.uint16]) {
          for (final numChannels in [1, 2]) {
            final src = Image(
                width: 64,
                height: 64,
                format: format,
                numChannels: numChannels);
            for (final p in src) {
              p
                ..r = p.x / 63 * src.maxChannelValue
                ..a = src.maxChannelValue;
            }
            for (final type in [QuantizerType.neural, QuantizerType.octree]) {
              final gif = GifEncoder(quantizerType: type).encode(src);
              for (final p in decodeGif(gif)!) {
                final gray = closeTo(p.x / 63 * 255, 8);
                expect([p.r, p.g, p.b], everyElement(gray),
                    reason: '$src $type');
              }
            }
          }
        }
      });
    });

    test('ditherStrength applies to every frame', () {
      final frame = Image(width: 64, height: 16);
      for (final p in frame) {
        p
          ..r = p.x * 4
          ..g = p.x * 4
          ..b = p.x * 4;
      }
      final anim = frame.clone()..addFrame(frame.clone());
      final bytes = GifEncoder(
              numColors: 8, dither: DitherKernel.bayer4x4, ditherStrength: 0)
          .encode(anim);
      final decoded = decodeGif(bytes)!;
      expect(decoded.numFrames, equals(2));
      testImageEquals(decoded.frames[1], decoded.frames[0]);
    });
    test('small images keep their colors', () {
      for (final size in [1, 3]) {
        final image = Image(width: size, height: size);
        fill(image, color: ColorRgb8(200, 30, 40));
        final pixel = decodeGif(encodeGif(image))!.getPixel(0, 0);
        expect([pixel.r, pixel.g, pixel.b], [200, 30, 40],
            reason: 'size $size');
      }
    });
  });
}

void _expectGifRoundTrip(Image expected, Image actual) {
  expect(actual.width, equals(expected.width));
  expect(actual.height, equals(expected.height));
  expect(actual.numFrames, equals(expected.numFrames));
  expect(actual.loopCount, equals(expected.loopCount));
  for (var i = 0; i < expected.numFrames; ++i) {
    final e = expected.frames[i];
    final a = actual.frames[i];
    expect(a.frameDuration, equals(e.frameDuration), reason: 'frame $i');
    expect(imagesAreEqual(a, e), isTrue, reason: 'frame $i');
  }
}
