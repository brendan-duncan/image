import 'dart:io';
import 'dart:math' show max;
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

void main() {
  group('Format', () {
    group('png', () {
      test('decoding an animation keeps the loop count', () {
        final image = Image(width: 4, height: 4)
          ..addFrame(Image(width: 4, height: 4))
          ..loopCount = 2;
        expect(decodePng(encodePng(image))!.loopCount, 2);
      });

      const buck24Hash = 817446904;
      Image? buck24Image;

      test('luminanceAlpha', () async {
        final png = (await decodePngFile('test/_data/png/png_LA.png'))!;
        expect(png.numChannels, equals(2));
        final rgba = png.convert(numChannels: 4);
        await encodePngFile('$testOutputPath/png/png_LA_rgba.png', rgba);
      });

      test('hungry_180', () async {
        final png = (await decodePngFile('test/_data/png/hungry_180.png'))!;
        flip(png, direction: FlipDirection.horizontal);
        encodePngFile('$testOutputPath/png/hungry_180_flip.png', png);
      });

      test('transparencyAnim', () async {
        final g1 = await decodePngFile('test/_data/png/g1.png');
        final g2 = await decodePngFile('test/_data/png/g2.png');
        final g3 = await decodePngFile('test/_data/png/g3.png');
        g1!.addFrame(g2);
        g1.addFrame(g3);

        await encodePngFile('$testOutputPath/png/transparencyAnim.png', g1);
      });

      group('b1_1', () {
        final image = Image(
          width: 32,
          height: 32,
          format: Format.uint1,
          numChannels: 1,
        );
        for (final p in image) {
          final c = p.x < (32 - p.y) ? 1 : 0;
          p.r = c;
        }

        for (var filter in PngFilter.values) {
          test('b1_1_${filter.name}', () {
            final png = encodePng(image, filter: filter);
            File('$testOutputPath/png/b1_1_${filter.name}.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(png);

            final image2 = PngDecoder().decode(png)!;
            expect(image2, isNotNull);
            testImageEquals(image, image2);
          });
        }
      });

      group('b1_1', () {
        final image = Image(
          width: 32,
          height: 32,
          format: Format.uint1,
          numChannels: 1,
        );
        for (final p in image) {
          final c = p.x < (32 - p.y) ? 1 : 0;
          p.r = c;
        }

        for (var filter in PngFilter.values) {
          test('b1_1_${filter.name}', () {
            final png = encodePng(image, filter: filter);
            File('$testOutputPath/png/b1_1_${filter.name}.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(png);

            final image2 = PngDecoder().decode(png)!;
            expect(image2, isNotNull);
            testImageEquals(image, image2);
          });
        }
      });

      group('b1_1p', () {
        final image = Image(
          width: 32,
          height: 32,
          format: Format.uint1,
          withPalette: true,
        );
        image.palette!.setRgb(0, 255, 0, 0);
        image.palette!.setRgb(1, 0, 255, 0);
        for (final p in image) {
          final c = p.x < (32 - p.y) ? 1 : 0;
          p.index = c;
        }

        for (var filter in PngFilter.values) {
          test('b1_1p_${filter.name}', () {
            final png = encodePng(image, filter: filter);
            File('$testOutputPath/png/b1_p_${filter.name}.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(png);

            final image2 = PngDecoder().decode(png)!;
            expect(image2, isNotNull);
            testImageEquals(image, image2);
          });
        }
      });

      group('b2_1', () {
        final image = Image(
          width: 32,
          height: 32,
          format: Format.uint2,
          numChannels: 1,
        );
        for (final p in image) {
          final c = p.x < (32 - p.y) ? 3 : 0;
          p.r = c;
        }

        for (var filter in PngFilter.values) {
          test('b2_1_${filter.name}', () {
            // should encode to grayscale
            final png = encodePng(image, filter: filter);
            File('$testOutputPath/png/b2_1_${filter.name}.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(png);

            final image2 = PngDecoder().decode(png)!;
            expect(image2, isNotNull);
            testImageEquals(image, image2);
          });
        }
      });

      group('b2_1p', () {
        final image = Image(
          width: 32,
          height: 32,
          format: Format.uint2,
          withPalette: true,
        );
        for (var i = 0; i < 4; ++i) {
          image.palette!.setRgb(i, i * 85, i * 85, i * 85);
        }
        for (final p in image) {
          p.r = p.x >> 3;
        }

        for (var filter in PngFilter.values) {
          test('b2_1p_${filter.name}', () {
            // should encode to indexed
            final png = encodePng(image, filter: filter);
            File('$testOutputPath/png/b2_1p_${filter.name}.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(png);

            final image2 = PngDecoder().decode(png)!;
            expect(image2, isNotNull);
            testImageEquals(image, image2);
          });
        }
      });

      group('b4_1', () {
        final image = Image(
          width: 32,
          height: 32,
          format: Format.uint4,
          numChannels: 1,
        );
        for (final p in image) {
          final c = p.x < (32 - p.y) ? 31 : 0;
          p.r = c;
        }

        for (var filter in PngFilter.values) {
          test('b4_1_${filter.name}', () {
            // should encode to grayscale
            final png = encodePng(image, filter: filter);
            File('$testOutputPath/png/b4_1_${filter.name}.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(png);

            final image2 = PngDecoder().decode(png)!;
            expect(image2, isNotNull);
            testImageEquals(image, image2);
          });
        }
      });

      group('b4_1p', () {
        final image = Image(
          width: 32,
          height: 32,
          format: Format.uint4,
          withPalette: true,
        );
        for (var i = 0; i < 16; ++i) {
          image.palette!.setRgb(i, i * 17, i * 17, i * 17);
        }
        for (final p in image) {
          p.r = p.x >> 1;
        }

        for (var filter in PngFilter.values) {
          test('b4_1p_${filter.name}', () {
            // should encode to indexed
            final png = encodePng(image, filter: filter);
            File('$testOutputPath/png/b4_1p_${filter.name}.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(png);

            final image2 = PngDecoder().decode(png)!;
            expect(image2, isNotNull);
            testImageEquals(image, image2);
          });
        }
      });

      group('b8_3', () {
        final image = Image(width: 32, height: 32);
        for (final p in image) {
          final c = p.x < (32 - p.y) ? 255 : 0;
          p
            ..r = c
            ..g = c
            ..b = c;
        }

        for (var filter in PngFilter.values) {
          test('b8_3_${filter.name}', () {
            final png = encodePng(image, filter: filter);
            File('$testOutputPath/png/b8_3_${filter.name}.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(png);

            final image2 = PngDecoder().decode(png)!;
            expect(image2, isNotNull);
            testImageEquals(image, image2);
          });
        }
      });

      group('b8_3p', () {
        final image = Image(width: 32, height: 32, withPalette: true);
        for (var i = 0; i < 256; ++i) {
          image.palette!.setRgb(i, i, i, i);
        }
        for (final p in image) {
          p.r = p.x * 8;
        }

        for (var filter in PngFilter.values) {
          test('b8_3p_${filter.name}', () {
            final png = encodePng(image, filter: filter);
            File('$testOutputPath/png/b8_3p_${filter.name}.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(png);

            final image2 = PngDecoder().decode(png)!;
            expect(image2, isNotNull);
            testImageEquals(image, image2);
          });
        }
      });

      group('b16_3', () {
        final image = Image(width: 32, height: 32, format: Format.uint16);
        for (final p in image) {
          final c = p.x * 2114;
          p
            ..r = c
            ..g = c
            ..b = c;
        }

        for (var filter in PngFilter.values) {
          test('b8_3_${filter.name}', () {
            final png = encodePng(image, filter: filter);
            File('$testOutputPath/png/b16_3_${filter.name}.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(png);

            final image2 = PngDecoder().decode(png)!;
            expect(image2, isNotNull);
            testImageEquals(image, image2);

            for (final p in image2) {
              final c = p.x * 2114;
              expect(p, equals([c, c, c]));
            }
          });
        }
      });

      test('decode', () {
        final bytes = File('test/_data/png/buck_24.png').readAsBytesSync();
        final image = PngDecoder().decode(bytes)!;
        expect(image.width, equals(300));
        expect(image.height, equals(186));
        expect(image.numChannels, equals(3));
        expect(image.format, equals(Format.uint8));

        final hash = hashImage(image);
        expect(hash, equals(buck24Hash));

        buck24Image = image;
      });

      test('encode palette', () {
        final palette = PaletteUint8(256, 3);
        for (var i = 0; i < 256; ++i) {
          palette.setRgb(i, (i * 2) % 256, (i * 8) % 256, i);
        }
        final image = Image(
          width: 256,
          height: 256,
          numChannels: 1,
          palette: palette,
        );
        for (final p in image) {
          p.index = p.x % 256;
        }

        final png = encodePng(image);
        File('$testOutputPath/png/encode_palette.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png);

        final image2 = decodePng(png);
        expect(image2!.width, equals(image.width));
        expect(image2.height, equals(image.height));
        final p2 = image2.iterator..moveNext();
        for (final p in image) {
          expect(p, equals(p2.current));
          p2.moveNext();
        }
      });

      test('decode palette', () {
        final bytes = File('test/_data/png/buck_8.png').readAsBytesSync();
        final image = PngDecoder().decode(bytes)!;
        expect(image.width, equals(300));
        expect(image.height, equals(186));
        expect(image.numChannels, equals(3));
        expect(image.format, equals(Format.uint8));
        expect(image.hasPalette, equals(true));

        final png = encodePng(image);
        File('$testOutputPath/png/decode_palette.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png);
      });

      test('encode filter:none', () {
        final png = PngEncoder(filter: PngFilter.none).encode(buck24Image!);
        final file = File('$testOutputPath/png/encode_filter_none.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png);

        final png2 = decodePng(file.readAsBytesSync());
        final hash = hashImage(png2!);
        expect(hash, equals(buck24Hash));
      });

      test('encode filter:sub', () {
        final png = PngEncoder(filter: PngFilter.sub).encode(buck24Image!);
        final file = File('$testOutputPath/png/encode_filter_sub.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png);

        final png2 = decodePng(file.readAsBytesSync());
        final hash = hashImage(png2!);
        expect(hash, equals(buck24Hash));
      });

      test('encode filter:up', () {
        final png = PngEncoder(filter: PngFilter.up).encode(buck24Image!);
        final file = File('$testOutputPath/png/encode_filter_up.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png);

        final png2 = decodePng(file.readAsBytesSync());
        final hash = hashImage(png2!);
        expect(hash, equals(buck24Hash));
      });

      test('encode filter:average', () {
        final png = PngEncoder(filter: PngFilter.sub).encode(buck24Image!);
        final file = File('$testOutputPath/png/encode_filter_average.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png);

        final png2 = decodePng(file.readAsBytesSync());
        final hash = hashImage(png2!);
        expect(hash, equals(buck24Hash));
      });

      test('encode filter:paeth', () {
        final png = PngEncoder().encode(buck24Image!);
        final file = File('$testOutputPath/png/encode_filter_paeth.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png);

        final png2 = decodePng(file.readAsBytesSync());
        final hash = hashImage(png2!);
        expect(hash, equals(buck24Hash));
      });

      test('decodeAnimation', () {
        const files = [
          ['test/_data/png/apng/test_apng.png', 2, 'test_apng'],
          ['test/_data/png/apng/test_apng2.png', 60, 'test_apng2'],
          ['test/_data/png/apng/test_apng3.png', 19, 'test_apng3'],
        ];

        for (var f in files) {
          final bytes = File(f[0] as String).readAsBytesSync();
          final anim = PngDecoder().decode(bytes)!;
          expect(anim.numFrames, equals(f[1]));

          for (var i = 0; i < anim.numFrames; ++i) {
            final png = PngEncoder().encode(anim.getFrame(i));
            File('$testOutputPath/png/${f[2]}-$i.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(png);
          }
        }
      });

      test('encodeAnimation', () {
        final anim = Image(width: 480, height: 120)..loopCount = 10;
        for (var i = 0; i < 10; i++) {
          final frame = i == 0 ? anim : anim.addFrame();
          drawString(frame, i.toString(), font: arial48, x: 100, y: 60);
        }

        final png = encodePng(anim);
        File('$testOutputPath/png/encodeAnimation.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png);

        final decoder = PngDecoder();
        final anim2 = decoder.decode(png)!;
        expect(decoder.info.numFrames, equals(10));
        expect(decoder.info.repeat, equals(10));
        // Note: PngDecoder.decode doesn't copy info.repeat to the decoded
        // Image's loopCount, so anim2.loopCount is 0 here.
        expect(anim2.width, equals(480));
        expect(anim2.height, equals(120));
        expect(anim2.numFrames, equals(10));
        for (var i = 0; i < 10; ++i) {
          testImageEquals(anim.frames[i], anim2.frames[i]);
        }
        // Each frame draws a different digit.
        expect(imagesAreEqual(anim2.frames[0], anim2.frames[1]), isFalse);
      });

      test('encodeAnimation with mulitple single frame Images', () {
        final encoder = PngEncoder()..start(10);
        final frames = <Image>[];
        for (var i = 0; i < 10; i++) {
          final frame = Image(width: 480, height: 120)..loopCount = 10;
          drawString(frame, i.toString(), font: arial48, x: 100, y: 60);
          encoder.addFrame(frame);
          frames.add(frame);
        }

        final png = encoder.finish()!;
        File('$testOutputPath/png/encodeAnimation.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png);

        final decoder = PngDecoder();
        final anim = decoder.decode(png)!;
        expect(decoder.info.numFrames, equals(10));
        expect(anim.width, equals(480));
        expect(anim.height, equals(120));
        expect(anim.numFrames, equals(10));
        for (var i = 0; i < 10; ++i) {
          testImageEquals(frames[i], anim.frames[i]);
        }
        expect(imagesAreEqual(anim.frames[0], anim.frames[9]), isFalse);
      });

      test('textData', () {
        final img = Image(width: 16, height: 16, textData: {"foo": "bar"});
        final png = PngEncoder().encode(img);
        final img2 = PngDecoder().decode(png);
        expect(img2?.width, equals(img.width));
        expect(img2?.textData?["foo"], equals("bar"));
      });

      test('pHYs', () {
        final img = Image(width: 16, height: 16);
        const phys1 = PngPhysicalPixelDimensions(
          xPxPerUnit: 1000,
          yPxPerUnit: 1000,
          unitSpecifier: PngPhysicalPixelDimensions.unitMeter,
        );
        final png1 = PngEncoder(pixelDimensions: phys1).encode(img);
        final dec1 = PngDecoder()..decode(png1);
        expect(dec1.info.pixelDimensions, phys1);

        final phys2 = PngPhysicalPixelDimensions.dpi(144, 288);
        final png2 = PngEncoder(pixelDimensions: phys2).encode(img);
        final dec2 = PngDecoder()..decode(png2);
        expect(dec2.info.pixelDimensions, isNot(phys1));
        expect(dec2.info.pixelDimensions, phys2);
      });

      test('iCCP', () {
        final bytes = File('test/_data/png/iCCP.png').readAsBytesSync();
        final image = PngDecoder().decode(bytes)!;
        expect(image.iccProfile, isNotNull);
        expect(image.iccProfile!.data, isNotNull);

        final png = PngEncoder().encode(image);

        final image2 = PngDecoder().decode(png)!;
        expect(image2.iccProfile, isNotNull);
        expect(image2.iccProfile!.data, isNotNull);
        expect(
          image2.iccProfile!.data.length,
          equals(image.iccProfile!.data.length),
        );
      });

      test('iCCP keyword is always one PNG allows', () {
        // A keyword is 1 to 79 Latin-1 printable bytes with no leading,
        // trailing or doubled space; a profile named otherwise gets a default
        String keywordOf(String name) {
          final image = Image(width: 1, height: 1)
            ..iccProfile = IccProfile(name, IccProfileCompression.none,
                Uint8List.fromList(List<int>.generate(32, (i) => i)));
          final png = PngEncoder().encode(image);
          var p = 8;
          while (p + 8 <= png.length) {
            final size = (png[p] << 24) |
                (png[p + 1] << 16) |
                (png[p + 2] << 8) |
                png[p + 3];
            if (String.fromCharCodes(png.sublist(p + 4, p + 8)) == 'iCCP') {
              final end = png.indexOf(0, p + 8);
              return String.fromCharCodes(png.sublist(p + 8, end));
            }
            p += 12 + size;
          }
          fail('no iCCP chunk');
        }

        expect(keywordOf('sRGB IEC61966-2.1'), equals('sRGB IEC61966-2.1'));
        expect(keywordOf('Café'), equals('Café'));
        for (final bad in [
          '',
          ' lead',
          'trail ',
          'dou  ble',
          'x' * 80,
          'tab\there',
          'Ж',
        ]) {
          expect(keywordOf(bad), equals('ICC_PROFILE'), reason: '"$bad"');
        }
        expect(keywordOf('x' * 79), equals('x' * 79));
      });

      // Issue #518: an interlaced image less than 5 pixels wide has empty
      // passes, and no filter type bytes are present in an empty pass.
      for (final size in ['01', '02', '03', '04']) {
        test('interlaced s${size}i3p01 matches s${size}n3p01', () {
          final interlaced = PngDecoder().decode(
              File('test/_data/png/s${size}i3p01.png').readAsBytesSync())!;
          final expected = PngDecoder().decode(
              File('test/_data/png/s${size}n3p01.png').readAsBytesSync())!;
          testImageEquals(expected, interlaced);
        });
      }

      final dir = Directory('test/_data/png');
      final files = dir.listSync();

      for (var f in files) {
        if (f is! File || !f.path.endsWith('.png')) {
          continue;
        }

        // PngSuite File naming convention:
        // filename:                                g04i2c08.png
        //                                          || ||||
        //  test feature (in this case gamma) ------+| ||||
        //  parameter of test (here gamma-value) ----+ ||||
        //  interlaced or non-interlaced --------------+|||
        //  color-type (numerical) ---------------------+||
        //  color-type (descriptive) --------------------+|
        //  bit-depth ------------------------------------+
        //
        //  color-type:
        //
        //    0g - grayscale
        //    2c - rgb color
        //    3p - paletted
        //    4a - grayscale + alpha channel
        //    6a - rgb color + alpha channel
        //    bit-depth:
        //      01 - with color-type 0, 3
        //      02 - with color-type 0, 3
        //      04 - with color-type 0, 3
        //      08 - with color-type 0, 2, 3, 4, 6
        //      16 - with color-type 0, 2, 4, 6
        //      interlacing:
        //        n - non-interlaced
        //        i - interlaced
        final name = f.uri.pathSegments.last;

        test(name, () {
          final file = f;

          // x* png's are corrupted and are supposed to crash.
          if (name.startsWith('x')) {
            try {
              final image = PngDecoder().decode(file.readAsBytesSync());
              expect(image, isNull);
            } catch (e) {
              // noop
            }
          } else {
            final anim = PngDecoder().decode(file.readAsBytesSync());
            expect(anim, isNotNull);
            if (anim != null) {
              if (anim.numFrames == 1) {
                final png = PngEncoder().encode(anim);
                File('$testOutputPath/png/$name.png')
                  ..createSync(recursive: true)
                  ..writeAsBytesSync(png);

                final i1 = PngDecoder().decode(png);
                expect(i1, isNotNull);
                expect(i1!.width, equals(anim.width));
                expect(i1.height, equals(anim.height));
                expect(i1.format, equals(anim.format));
                expect(i1.numChannels, equals(anim.numChannels));
                for (final p in i1) {
                  final p2 = anim.getPixel(p.x, p.y);
                  expect(p, equals(p2));
                }
              } else {
                for (var i = 0; i < anim.numFrames; ++i) {
                  final png = PngEncoder().encode(anim.getFrame(i));
                  File('$testOutputPath/png/$name-$i.png')
                    ..createSync(recursive: true)
                    ..writeAsBytesSync(png);
                }
              }
            }
          }
        });
      }
    });

    test('16-bit grayscale tRNS color is transparent', () {
      // tbwn0g16 and tbbn2c16 are the same picture as 16-bit gray and RGB.
      final gray =
          decodePng(File('test/_data/png/tbwn0g16.png').readAsBytesSync())!;
      final rgb =
          decodePng(File('test/_data/png/tbbn2c16.png').readAsBytesSync())!;
      var transparent = 0;
      for (final p in gray) {
        expect(p.a == 0, equals(rgb.getPixel(p.x, p.y).a == 0));
        if (p.a == 0) {
          transparent++;
        }
      }
      expect(transparent, greaterThan(0));
    });

    test('large frames are split into chunks with consecutive sequence numbers',
        () {
      // Noise doesn't compress, so each frame needs several data chunks.
      var seed = 1;
      Image noise() {
        final image = Image(width: 256, height: 256);
        for (final p in image) {
          seed = (seed * 1103515245 + 12345) & 0x7fffffff;
          p.setRgb(seed & 0xff, (seed >> 8) & 0xff, (seed >> 16) & 0xff);
        }
        return image;
      }

      final anim = noise()
        ..addFrame(noise())
        ..addFrame(noise());
      final png = encodePng(anim);

      final bd = ByteData.sublistView(png);
      final sequence = <int>[];
      var idatChunks = 0;
      var fdatChunks = 0;
      for (var offset = 8; offset < png.length;) {
        final length = bd.getUint32(offset);
        final type = String.fromCharCodes(png.sublist(offset + 4, offset + 8));
        if (type == 'fcTL' || type == 'fdAT') {
          sequence.add(bd.getUint32(offset + 8));
        }
        if (type == 'IDAT') {
          idatChunks++;
        } else if (type == 'fdAT') {
          fdatChunks++;
        }
        offset += 12 + length;
      }
      expect(idatChunks, greaterThan(1));
      expect(fdatChunks, greaterThan(2));
      expect(sequence, equals(List<int>.generate(sequence.length, (i) => i)));

      final decoded = decodePng(png)!;
      expect(decoded.numFrames, equals(3));
      for (var i = 0; i < 3; ++i) {
        testImageEquals(decoded.frames[i], anim.frames[i]);
      }
    });

    group('palettes', () {
      void expectSameColors(Image image, Image expected,
          {num tolerance = 0, String? reason}) {
        final to = image.iterator..moveNext();
        num worst = 0;
        for (final p in expected) {
          final q = to.current;
          worst = max(worst, (q.aNormalized - p.aNormalized).abs());
          // The color of a transparent pixel can't be seen.
          if (p.a > 0) {
            worst = [
              worst,
              (q.rNormalized - p.rNormalized).abs(),
              (q.gNormalized - p.gNormalized).abs(),
              (q.bNormalized - p.bNormalized).abs(),
            ].reduce(max);
          }
          to.moveNext();
        }
        expect(worst, lessThanOrEqualTo(tolerance), reason: reason);
      }

      // Encodes [image] and decodes it as an animation and frame by frame,
      // expecting the same colors and alpha. Returns the first frame.
      Image roundTrip(Image image, {PngEncoder? encoder, num tolerance = 0}) {
        final png = (encoder ?? PngEncoder()).encode(image);
        final decoded = decodePng(png)!;
        expect(decoded.numFrames, equals(image.numFrames));
        for (var i = 0; i < image.numFrames; ++i) {
          for (final d in [decoded.frames[i], decodePng(png, frame: i)!]) {
            expectSameColors(d, image.frames[i],
                tolerance: tolerance, reason: 'frame $i');
          }
        }
        return decodePng(png, frame: 0)!;
      }

      // An image with all colors of [palette], which is filled with a part of a
      // sequence of 1001 different colors.
      Image paletteImage(Palette palette,
          {int start = 0, Format format = Format.uint8}) {
        final m = palette.maxChannelValue;
        for (var i = 0; i < palette.numColors; ++i) {
          final c = start + i;
          palette.setRgba(i, m * (c % 7) / 6, m * (c % 11) / 10,
              m * (c % 13) / 12, m * (c % 5) / 4);
        }
        final image =
            Image(width: 40, height: 30, format: format, palette: palette);
        for (final p in image) {
          p.index = (p.y * 40 + p.x) % palette.numColors;
        }
        return image;
      }

      test('animated GIFs keep their colors and transparency', () {
        for (final (name, hasPalette, hasAlpha) in [
          ('animated.gif', true, true),
          ('anim_palette.gif', false, false),
          ('palette_remap.gif', false, false),
        ]) {
          final gif = File('test/_data/gif/$name').readAsBytesSync();
          final decoded = roundTrip(decodeGif(gif)!);
          expect(decoded.hasPalette, equals(hasPalette), reason: name);
          expect(decoded.hasAlpha, equals(hasAlpha), reason: name);
        }
      });

      test('frames with the same palette keep it', () {
        for (final (format, numColors) in [
          (Format.uint1, 2),
          (Format.uint2, 4),
          (Format.uint4, 16),
          (Format.uint8, 256),
        ]) {
          Image frame() =>
              paletteImage(PaletteUint8(numColors, 4), format: format);
          final image = frame()..addFrame(frame());
          final decoded = roundTrip(image);
          expect(decoded.format, equals(format));
          expect(decoded.toUint8List(), equals(image.toUint8List()));
          expect(decoded.palette!.toUint8List(),
              equals(image.palette!.toUint8List()));
        }
      });

      test('frames with different palettes', () {
        // 150 colors, 30 of them fully transparent.
        final image = paletteImage(PaletteUint8(100, 4))
          ..addFrame(paletteImage(PaletteUint8(150, 4)))
          ..addFrame(paletteImage(PaletteUint8(100, 4), start: 50));
        expect(roundTrip(image).palette!.numColors, equals(121));

        // Too many colors for one palette.
        final many = paletteImage(PaletteUint8(200, 4))
          ..addFrame(paletteImage(PaletteUint8(200, 4), start: 200));
        var decoded = roundTrip(many);
        expect(decoded.hasPalette, isFalse);
        expect(decoded.numChannels, equals(4));

        // Only the colors that are used count, here 3 opaque ones per frame.
        for (final p in many.frames.expand((frame) => frame)) {
          p.index = p.x % 3 * 5 + 4;
        }
        decoded = roundTrip(many);
        expect(decoded.palette!.numColors, equals(6));
        expect(decoded.numChannels, equals(3));
      });

      test('frames of different kinds', () {
        Image frame(int numChannels) =>
            Image(width: 40, height: 30, numChannels: numChannels)
              ..clear(ColorRgba8(50, 100, 150, 200));
        Image indexed(Format format) =>
            paletteImage(PaletteUint8(16, 4), format: format);

        roundTrip(frame(3)..addFrame(frame(4)));
        roundTrip(frame(4)..addFrame(indexed(Format.uint8)));
        roundTrip(indexed(Format.uint8)..addFrame(frame(2)));
        roundTrip(indexed(Format.uint4)..addFrame(indexed(Format.uint8)));
      });

      test('an encoder can be used again', () {
        final encoder = PngEncoder();
        for (final start in [0, 200]) {
          final image = paletteImage(PaletteUint8(100, 3), start: start);
          roundTrip(
              Image.from(image)
                ..addFrame(paletteImage(PaletteUint8(100, 3), start: 100)),
              encoder: encoder);
          roundTrip(image, encoder: encoder);
        }
      });

      test('frames keep their metadata', () {
        final image = paletteImage(PaletteUint8(100, 3))
          ..frameDuration = 40
          ..textData = {'Title': 'first'}
          ..iccProfile = IccProfile(
              'profile', IccProfileCompression.none, Uint8List.fromList([1, 2]))
          ..exif.imageIfd['Artist'] = 'Jane'
          ..addFrame(paletteImage(PaletteUint8(100, 3), start: 50)
            ..frameDuration = 70);
        final decoded = decodePng(encodePng(image))!;
        expect(decoded.frames.map((f) => f.frameDuration), equals([40, 70]));
        expect(decoded.textData, equals({'Title': 'first'}));
        expect(decoded.iccProfile!.decompressed(), equals([1, 2]));
        expect(decoded.exif.imageIfd['Artist'].toString(), equals('Jane'));
      });

      test('palettes that a PNG cannot store', () {
        for (final (format, palette) in [
          (Format.uint8, PaletteUint8(300, 4)),
          (Format.uint16, PaletteUint8(1000, 3)),
          (Format.uint16, PaletteUint8(200, 3)),
          (Format.uint8, PaletteUint16(200, 3)),
          (Format.uint4, PaletteFloat32(16, 4)),
        ]) {
          final image = paletteImage(palette, format: format);
          final animation = Image.from(image)..addFrame(Image.from(image));
          for (final i in [image, animation]) {
            expect(roundTrip(i, tolerance: 1 / 255).hasPalette, isFalse);
          }
        }
      });
    });

    group('invalid image data', () {
      // [png] with the data of its last IDAT chunk replaced by [edit], and
      // the chunk's CRC updated to match.
      Uint8List editIdat(
          Uint8List png, Uint8List Function(Uint8List data) edit) {
        final bd = ByteData.sublistView(png);
        var last = -1;
        for (var offset = 8; offset < png.length;) {
          if (String.fromCharCodes(png.sublist(offset + 4, offset + 8)) ==
              'IDAT') {
            last = offset;
          }
          offset += 12 + bd.getUint32(offset);
        }
        final offset = last;
        final length = bd.getUint32(offset);
        final data = edit(png.sublist(offset + 8, offset + 8 + length));
        final chunk = Uint8List(12 + data.length);
        ByteData.sublistView(chunk)
          ..setUint32(0, data.length)
          ..setUint32(
              8 + data.length, getCrc32([...'IDAT'.codeUnits, ...data]));
        chunk
          ..setRange(4, 8, 'IDAT'.codeUnits)
          ..setRange(8, 8 + data.length, data);
        return Uint8List.fromList([
          ...png.sublist(0, offset),
          ...chunk,
          ...png.sublist(offset + 12 + length),
        ]);
      }

      test('unknown filter type', () {
        // Small enough for a single IDAT chunk.
        final png = editIdat(encodePng(Image(width: 8, height: 8)), (zlib) {
          final rows = const ZLibDecoder().decodeBytes(zlib);
          rows[0] = 5;
          return const ZLibEncoder().encodeBytes(rows);
        });
        expect(decodePng(png), isNull);
      });

      test('wrong Adler-32', () {
        // The checksum follows the last row, so decoding the rows alone
        // doesn't check it.
        final png = editIdat(
            File('test/_data/png/buck_24.png').readAsBytesSync(),
            (data) => data..[data.length - 1] ^= 0xff);
        expect(decodePng(png), isNull);
      });

      test('IDAT inflating far past the image', () {
        // Inflated in small steps, so only the rows are inflated, not the
        // megabytes of zeros after them.
        final source = Image(width: 100, height: 100, numChannels: 4)
          ..clear(ColorRgba8(10, 20, 30, 40));
        final png = editIdat(encodePng(source), (zlib) {
          final rows = const ZLibDecoder().decodeBytes(zlib);
          return const ZLibEncoder()
              .encodeBytes([...rows, ...Uint8List(8 << 20)]);
        });
        final image = decodePng(png)!;
        expect(image.width, 100);
        expect(image.getPixel(99, 99), ColorRgba8(10, 20, 30, 40));
      });
    });

    group('ICC profile', () {
      test('invalid compressed data', () {
        final icc = IccProfile('p', IccProfileCompression.deflate,
            Uint8List.fromList([0x78, 0x9c, 0xff, 0xff, 0xff, 0xff]));
        expect(icc.decompressed, throwsA(isA<ImageException>()));
      });

      test('wrong Adler-32', () {
        final zlib = const ZLibEncoder().encodeBytes(List.filled(100, 7));
        zlib[zlib.length - 1] ^= 0xff;
        final icc = IccProfile('p', IccProfileCompression.deflate, zlib);
        expect(icc.decompressed, throwsA(isA<ImageException>()));
      });
    });
  });
}
