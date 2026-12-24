import 'dart:io';
import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

void main() {
  group('Format', () {
    group('tiff', () {
      test('encodes a one channel palette as its colors', () {
        final image =
            Image(width: 2, height: 1, numChannels: 1, withPalette: true);
        image.palette!
          ..setRed(0, 10)
          ..setRed(1, 250);
        image.setPixelIndex(1, 0, 1);
        final decoded = decodeTiff(encodeTiff(image))!;
        expect([for (final p in decoded) p.r], [10, 250]);
      });

      test('keeps the alpha of an 8 bit palette', () {
        final image =
            Image(width: 2, height: 1, numChannels: 4, withPalette: true);
        image.palette!
          ..setRgba(0, 10, 20, 30, 0)
          ..setRgba(1, 40, 50, 60, 128);
        image.getPixel(1, 0).index = 1;

        final decoded = decodeTiff(encodeTiff(image))!;

        expect(decoded.getPixel(0, 0), equals([10, 20, 30, 0]));
        expect(decoded.getPixel(1, 0), equals([40, 50, 60, 128]));
      });

      test('encodes a gray and alpha palette as its colors', () {
        for (final format in [Format.uint1, Format.uint4, Format.uint8]) {
          final image = Image(
              width: 2,
              height: 1,
              format: format,
              numChannels: 2,
              withPalette: true);
          image.palette!
            ..set(0, 0, 10)
            ..set(0, 1, 20)
            ..set(1, 0, 250)
            ..set(1, 1, 100);
          image.setPixelIndex(1, 0, 1);
          final decoded = decodeTiff(encodeTiff(image))!;
          expect([
            for (final p in decoded) [...p]
          ], [
            [10, 20],
            [250, 100]
          ], reason: '$format');
        }
      });

      test('deflate.tif', () async {
        final bytes = File('test/_data/tiff/deflate.tif').readAsBytesSync();
        final i0 = decodeTiff(bytes);
        expect(i0, isNotNull);
        File('$testOutputPath/tif/deflate.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(encodePng(i0!));
      });

      test('16bit colormap', () async {
        final bytes = File('test/_data/tiff/CNSW_crop.tif').readAsBytesSync();
        final i1 = decodeTiff(bytes);
        expect(i1, isNotNull);
        final o1 = i1!.convert(format: Format.uint8);
        File('$testOutputPath/tif/CNSW_crop.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(encodePng(o1));
      });

      test('encode', () async {
        final i0 = Image(width: 256, height: 256);
        for (final p in i0) {
          p
            ..r = p.x
            ..g = p.y;
        }
        await encodeTiffFile('$testOutputPath/tif/colors.tif', i0);
        final i1 = await decodeTiffFile('$testOutputPath/tif/colors.tif');
        expect(i1, isNotNull);
        expect(i1!.width, equals(i0.width));
        expect(i1.height, equals(i0.height));
        for (final p in i1) {
          expect(p.r, equals(p.x));
          expect(p.g, equals(p.y));
          expect(p.b, equals(0));
          expect(p.a, equals(255));
        }

        final i3p = Image(
          width: 256,
          height: 256,
          numChannels: 4,
          withPalette: true,
        );
        for (var i = 0; i < 256; ++i) {
          i3p.palette!.setRgba(i, i, i, i, 255);
        }
        for (final p in i3p) {
          p.index = p.x;
        }
        await encodeTiffFile('$testOutputPath/tif/palette.tif', i3p);
        final i3p2 = await decodeTiffFile('$testOutputPath/tif/palette.tif');
        expect(i3p2, isNotNull);
        expect(i3p2!.width, equals(i3p.width));
        expect(i3p2.height, equals(i3p.height));
        expect(i3p2.hasPalette, isTrue);
        for (final p in i3p2) {
          expect(p.r, equals(p.x));
          expect(p.g, equals(p.x));
          expect(p.b, equals(p.x));
          expect(p.a, equals(255));
        }

        final img = (await decodeJpgFile('test/_data/jpg/big_buck_bunny.jpg'))!;
        await encodeTiffFile('$testOutputPath/tif/big_buck_bunny.tif', img);
      });

      const name = 'cmyk';
      test(name, () {
        final bytes = File('test/_data/tiff/$name.tif').readAsBytesSync();
        final i0 = decodeTiff(bytes)!;
        final i1 = i0.isHdrFormat ? i0.convert(format: Format.uint8) : i0;
        File('$testOutputPath/tif/$name.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(encodePng(i1));
      });

      final dir = Directory('test/_data/tiff');
      final files = dir.listSync();

      group('getInfo', () {
        for (var f in files.whereType<File>()) {
          if (!f.path.endsWith('.tif')) {
            continue;
          }

          final name = f.uri.pathSegments.last;
          test(name, () {
            final bytes = f.readAsBytesSync();

            final info = TiffDecoder().startDecode(bytes);
            expect(info, isNotNull);
            final expectedInfo = _expectedInfo[name];
            if (info != null && expectedInfo != null) {
              expect(info.width, equals(expectedInfo['width']));
              expect(info.height, equals(expectedInfo['height']));
              expect(info.bigEndian, equals(expectedInfo['bigEndian']));
              final images = expectedInfo['images'] as List;
              expect(info.images.length, equals(images.length));
              for (var i = 0; i < info.images.length; ++i) {
                final i1 = info.images[i];
                final i2 = images[i] as Map;
                expect(i1.width, equals(i2['width']));
                expect(i1.height, equals(i2['height']));
                expect(i1.photometricType, equals(i2['photometricType']));
                expect(i1.compression, equals(i2['compression']));
                expect(i1.bitsPerSample, equals(i2['bitsPerSample']));
                expect(i1.samplesPerPixel, equals(i2['samplesPerPixel']));
                expect(i1.imageType, equals(i2['imageType']));
                expect(i1.tiled, equals(i2['tiled']));
                expect(i1.tileWidth, equals(i2['tileWidth']));
                expect(i1.tileHeight, equals(i2['tileHeight']));
                expect(i1.predictor, equals(i2['predictor']));
                if (i1.colorMap == null) {
                  expect(i2['colorMap'], isNull);
                } else {
                  expect(i2['colorMap'], isNotNull);
                  final cm = i2['colorMap'] as List;
                  expect(i1.colorMap!, equals(cm));
                }
              }
            }
          });
        }
      });

      group('decode', () {
        for (var f in files.whereType<File>()) {
          if (!f.path.endsWith('.tif')) {
            continue;
          }

          final name = f.uri.pathSegments.last;
          test(name, () {
            final bytes = f.readAsBytesSync();
            final image = decodeTiff(bytes);
            expect(image, isNotNull);
            expect(image!.width, isNot(0));
            expect(image.height, isNot(0));
            expect(image.exif, isNotNull);

            final info = TiffDecoder().startDecode(bytes)!;
            expect(image.width, equals(info.width));
            expect(image.height, equals(info.height));
            expect(image.numFrames, equals(info.images.length));
            // A blank decode would have a single value everywhere.
            final first = image.getPixel(0, 0).toList();
            expect(image.any((p) => !_listEquals(p.toList(), first)), isTrue,
                reason: 'every pixel is $first');

            final ref = _sameAs[name];
            if (ref != null) {
              final refImage = decodeTiff(
                File('test/_data/tiff/${ref.$1}').readAsBytesSync(),
              )!;
              expectImagesClose(refImage, image, tolerance: ref.$2);
            }
            final pngRef = _pngRef[name];
            if (pngRef != null) {
              final refImage = decodePng(
                File('test/_data/tiff/${pngRef.$1}').readAsBytesSync(),
              )!;
              expectImagesClose(refImage, image, tolerance: pngRef.$2);
            }
            if (name == 'cmyk.tif') {
              // Converted from CMYK without a color profile, so only roughly
              // equal to the RGB version of the same picture.
              final rgb = decodeTiff(
                File('test/_data/tiff/small.tif').readAsBytesSync(),
              )!;
              expect(_meanAbsDiff(rgb, image), lessThan(10));
            }

            final i0 = image;
            final i1 = i0.isHdrFormat ? i0.convert(format: Format.uint8) : i0;

            File('$testOutputPath/tif/$name.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(encodePng(i1));

            final tif = encodeTiff(image);
            File('$testOutputPath/tif/$name.tif')
              ..createSync(recursive: true)
              ..writeAsBytesSync(tif);

            final i2 = decodeTiff(tif);
            expect(i2, isNotNull);
            expect(i2!.width, equals(image.width));
            expect(i2.height, equals(image.height));

            // The encoder writes only the first frame, uncompressed, and
            // converts HDR formats to uint8; otherwise it is lossless.
            if (!_roundTripBroken.contains(name)) {
              final expected =
                  i0.isHdrFormat ? i0.convert(format: Format.uint8) : i0;
              expect(i2.format, equals(expected.format));
              expect(i2.numChannels, equals(expected.numChannels));
              expect(i2.hasPalette, equals(expected.hasPalette));
              expect(imagesAreEqual(i2, expected), isTrue);
            }

            final i3 = i2.isHdrFormat ? i2.convert(format: Format.uint8) : i2;
            File('$testOutputPath/tif/$name-2.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(encodePng(i3));
          });
        }
      });

      test("multipageTiff", () {
        final f = files.whereType<File>().firstWhere(
              (x) => x.path.endsWith("UF1_id1cS2300G0C2.tif"),
            );
        final bytes = f.readAsBytesSync();
        final image = decodeTiff(bytes);
        expect(image, isNotNull);
        expect(image!.frames, isNotNull);
        expect(image.frames.length, equals(8));
        for (int i = 0; i < image.frames.length; i++) {
          expect(image.frames[i].width, isNot(0));
          expect(image.frames[i].height, isNot(0));
        }

        final image2 = decodeTiff(bytes, frame: 2);
        expect(image2, isNotNull);
        expect(image.frames[2].width, equals(image2!.width));
      });
    });
  });
}

// Files holding the same picture as another file in a different encoding,
// with the per-channel tolerance their decodes must agree within.
const _sameAs = {
  'predictor_float32_lzw.tif': ('predictor_float32_none.tif', 0),
  'predictor_float32_deflate_big_endian.tif': ('predictor_float32_none.tif', 0),
  'lzw_strips.tif': ('small.tif', 0),
  'lzw_tiled.tif': ('small.tif', 0),
  'bitonal_lzw.tif': ('bitonal_none.tif', 0),
  'bitonal_zip.tif': ('bitonal_none.tif', 0),
  'ccittt_t4_1d_nofill.tif': ('ccitt_t6.tif', 0),
  'ccitt_t4_1d_fill.tif': ('ccitt_t6.tif', 0),
  'ccitt_t4_2d_fill.tif': ('ccitt_t6.tif', 0),
  'ccitt_t4_2d_nofill.tif': ('ccitt_t6.tif', 0),
  'dtm64float.tif': ('dtm32float.tif', 0),
  'dtm_test.tif': ('dtm32float.tif', 0),
  'float16.tif': ('float32.tif', 0.001),
};

// Files with a PNG of the picture libtiff decodes from them, and the
// per-channel tolerance (libtiff converts YCbCr to RGB in fixed point).
// The partial last strip and the PackBits no-op are covered by
// packbits_partial_strip.tif.
const _pngRef = {
  'packbits_partial_strip.tif': ('packbits_partial_strip.png', 0),
  'ycbcr_420_raw.tif': ('ycbcr_420.png', 3),
  'ycbcr_420_packbits.tif': ('ycbcr_420.png', 3),
  'ycbcr_422_packbits.tif': ('ycbcr_422.png', 3),
  'ycbcr_444_packbits.tif': ('ycbcr_444.png', 3),
  // From the libtiff test images (test/images): old-style JPEG with one scan
  // split across strips, LZW from before libtiff 5, and a Group 3 line that
  // changes color at every pixel. libjpeg rounds the old-style JPEG a
  // little differently.
  'ojpeg_multi_strip.tif': ('ojpeg_multi_strip.png', 4),
  'lzw_compat.tif': ('lzw_compat.png', 0),
  'ccitt_t4_1d_alternating.tif': ('ccitt_t4_1d_alternating.png', 0),
  // Compressed by libtiff, except for the big endian files.
  'predictor_rgb8_deflate.tif': ('predictor_rgb8.png', 0),
  'predictor_gray16_lzw.tif': ('predictor_gray16.png', 0),
  'predictor_gray16_deflate_big_endian.tif': ('predictor_gray16.png', 0),
  'gray16_deflate_big_endian.tif': ('predictor_gray16.png', 0),
  'gray16_tiled_big_endian.tif': ('gray16_tiled.png', 0),
};

// 4 bit RGB is written as 8 bit.
const _roundTripBroken = {'rgb4_strips.tif'};

bool _listEquals(List<num> a, List<num> b) {
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; ++i) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}

double _meanAbsDiff(Image a, Image b) {
  expect(b.width, equals(a.width));
  expect(b.height, equals(a.height));
  var sum = 0.0;
  for (final p in a) {
    final q = b.getPixel(p.x, p.y);
    sum += (p.r - q.r).abs() + (p.g - q.g).abs() + (p.b - q.b).abs();
  }
  return sum / (a.width * a.height * 3);
}

const _expectedInfo = {
  'aspect32float.tif': {
    'width': 10,
    'height': 8,
    'bigEndian': true,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 10,
        'height': 8,
        'photometricType': TiffPhotometricType.blackIsZero,
        'compression': 1,
        'bitsPerSample': 32,
        'samplesPerPixel': 1,
        'imageType': TiffImageType.gray,
        'tiled': false,
        'tileWidth': 10,
        'tileHeight': 8,
        'predictor': 1,
      },
    ],
  },
  'bitonal_lzw.tif': {
    'width': 100,
    'height': 100,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 100,
        'height': 100,
        'photometricType': TiffPhotometricType.whiteIsZero,
        'compression': 5,
        'bitsPerSample': 1,
        'samplesPerPixel': 1,
        'imageType': TiffImageType.bilevel,
        'tiled': false,
        'tileWidth': 100,
        'tileHeight': 100,
        'predictor': 1,
      },
    ],
  },
  'bitonal_none.tif': {
    'width': 100,
    'height': 100,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 100,
        'height': 100,
        'photometricType': TiffPhotometricType.whiteIsZero,
        'compression': 1,
        'bitsPerSample': 1,
        'samplesPerPixel': 1,
        'imageType': TiffImageType.bilevel,
        'tiled': false,
        'tileWidth': 100,
        'tileHeight': 100,
        'predictor': 1,
      },
    ],
  },
  'bitonal_zip.tif': {
    'width': 100,
    'height': 100,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 100,
        'height': 100,
        'photometricType': TiffPhotometricType.whiteIsZero,
        'compression': 8,
        'bitsPerSample': 1,
        'samplesPerPixel': 1,
        'imageType': TiffImageType.bilevel,
        'tiled': false,
        'tileWidth': 100,
        'tileHeight': 100,
        'predictor': 1,
      },
    ],
  },
  'ccittt_t4_1d_nofill.tif': {
    'width': 300,
    'height': 225,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 300,
        'height': 225,
        'photometricType': TiffPhotometricType.whiteIsZero,
        'compression': 3,
        'bitsPerSample': 1,
        'samplesPerPixel': 1,
        'imageType': TiffImageType.bilevel,
        'tiled': false,
        'tileWidth': 300,
        'tileHeight': 225,
        'predictor': 1,
      },
    ],
  },
  'ccitt_t4_1d_fill.tif': {
    'width': 300,
    'height': 225,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 300,
        'height': 225,
        'photometricType': TiffPhotometricType.whiteIsZero,
        'compression': 3,
        'bitsPerSample': 1,
        'samplesPerPixel': 1,
        'imageType': TiffImageType.bilevel,
        'tiled': false,
        'tileWidth': 300,
        'tileHeight': 225,
        'predictor': 1,
      },
    ],
  },
  'ccitt_t4_2d_fill.tif': {
    'width': 300,
    'height': 225,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 300,
        'height': 225,
        'photometricType': TiffPhotometricType.whiteIsZero,
        'compression': 3,
        'bitsPerSample': 1,
        'samplesPerPixel': 1,
        'imageType': TiffImageType.bilevel,
        'tiled': false,
        'tileWidth': 300,
        'tileHeight': 225,
        'predictor': 1,
      },
    ],
  },
  'ccitt_t4_2d_nofill.tif': {
    'width': 300,
    'height': 225,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 300,
        'height': 225,
        'photometricType': TiffPhotometricType.whiteIsZero,
        'compression': 3,
        'bitsPerSample': 1,
        'samplesPerPixel': 1,
        'imageType': TiffImageType.bilevel,
        'tiled': false,
        'tileWidth': 300,
        'tileHeight': 225,
        'predictor': 1,
      },
    ],
  },
  'ccitt_t6.tif': {
    'width': 300,
    'height': 225,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 300,
        'height': 225,
        'photometricType': TiffPhotometricType.whiteIsZero,
        'compression': 4,
        'bitsPerSample': 1,
        'samplesPerPixel': 1,
        'imageType': TiffImageType.bilevel,
        'tiled': false,
        'tileWidth': 300,
        'tileHeight': 225,
        'predictor': 1,
      },
    ],
  },
  'cmyk.tif': {
    'width': 300,
    'height': 225,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 300,
        'height': 225,
        'photometricType': TiffPhotometricType.cmyk,
        'compression': 5,
        'bitsPerSample': 8,
        'samplesPerPixel': 4,
        'imageType': TiffImageType.generic,
        'tiled': false,
        'tileWidth': 300,
        'tileHeight': 27,
        'predictor': 1,
      },
    ],
  },
  'dtm32float.tif': {
    'width': 10,
    'height': 8,
    'bigEndian': true,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 10,
        'height': 8,
        'photometricType': TiffPhotometricType.blackIsZero,
        'compression': 1,
        'bitsPerSample': 32,
        'samplesPerPixel': 1,
        'imageType': TiffImageType.gray,
        'tiled': false,
        'tileWidth': 10,
        'tileHeight': 8,
        'predictor': 1,
      },
    ],
  },
  'dtm64float.tif': {
    'width': 10,
    'height': 8,
    'bigEndian': true,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 10,
        'height': 8,
        'photometricType': TiffPhotometricType.blackIsZero,
        'compression': 1,
        'bitsPerSample': 64,
        'samplesPerPixel': 1,
        'imageType': TiffImageType.gray,
        'tiled': false,
        'tileWidth': 10,
        'tileHeight': 8,
        'predictor': 1,
      },
    ],
  },
  'dtm_test.tif': {
    'width': 10,
    'height': 8,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 10,
        'height': 8,
        'photometricType': TiffPhotometricType.blackIsZero,
        'compression': 1,
        'bitsPerSample': 32,
        'samplesPerPixel': 1,
        'imageType': TiffImageType.gray,
        'tiled': false,
        'tileWidth': 10,
        'tileHeight': 8,
        'predictor': 1,
      },
    ],
  },
  'float16.tif': {
    'width': 420,
    'height': 420,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 420,
        'height': 420,
        'photometricType': TiffPhotometricType.rgb,
        'compression': 1,
        'bitsPerSample': 16,
        'samplesPerPixel': 3,
        'imageType': TiffImageType.rgb,
        'tiled': false,
        'tileWidth': 420,
        'tileHeight': 420,
        'predictor': 1,
      },
    ],
  },
  'float1x32.tif': {
    'width': 420,
    'height': 420,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 420,
        'height': 420,
        'photometricType': TiffPhotometricType.blackIsZero,
        'compression': 1,
        'bitsPerSample': 32,
        'samplesPerPixel': 1,
        'imageType': TiffImageType.gray,
        'tiled': false,
        'tileWidth': 420,
        'tileHeight': 420,
        'predictor': 1,
      },
    ],
  },
  'float32.tif': {
    'width': 420,
    'height': 420,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 420,
        'height': 420,
        'photometricType': TiffPhotometricType.rgb,
        'compression': 1,
        'bitsPerSample': 32,
        'samplesPerPixel': 3,
        'imageType': TiffImageType.rgb,
        'tiled': false,
        'tileWidth': 420,
        'tileHeight': 420,
        'predictor': 1,
      },
    ],
  },
  'flow16int.tif': {
    'width': 10,
    'height': 8,
    'bigEndian': true,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 10,
        'height': 8,
        'photometricType': TiffPhotometricType.blackIsZero,
        'compression': 1,
        'bitsPerSample': 16,
        'samplesPerPixel': 1,
        'imageType': TiffImageType.gray,
        'tiled': false,
        'tileWidth': 10,
        'tileHeight': 8,
        'predictor': 1,
      },
    ],
  },
  'globe.tif': {
    'width': 256,
    'height': 256,
    'bigEndian': true,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 256,
        'height': 256,
        'photometricType': TiffPhotometricType.rgb,
        'compression': 5,
        'bitsPerSample': 8,
        'samplesPerPixel': 3,
        'imageType': TiffImageType.rgb,
        'tiled': false,
        'tileWidth': 256,
        'tileHeight': 256,
        'predictor': 2,
      },
    ],
  },
  'lzw_strips.tif': {
    'width': 300,
    'height': 225,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 300,
        'height': 225,
        'photometricType': TiffPhotometricType.rgb,
        'compression': 5,
        'bitsPerSample': 8,
        'samplesPerPixel': 3,
        'imageType': TiffImageType.rgb,
        'tiled': false,
        'tileWidth': 300,
        'tileHeight': 9,
        'predictor': 2,
      },
    ],
  },
  'lzw_tiled.tif': {
    'width': 300,
    'height': 225,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 300,
        'height': 225,
        'photometricType': TiffPhotometricType.rgb,
        'compression': 5,
        'bitsPerSample': 8,
        'samplesPerPixel': 3,
        'imageType': TiffImageType.rgb,
        'tiled': true,
        'tileWidth': 256,
        'tileHeight': 256,
        'predictor': 2,
      },
    ],
  },
  'small.tif': {
    'width': 300,
    'height': 225,
    'bigEndian': false,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 300,
        'height': 225,
        'photometricType': TiffPhotometricType.rgb,
        'compression': 1,
        'bitsPerSample': 8,
        'samplesPerPixel': 3,
        'imageType': TiffImageType.rgb,
        'tiled': false,
        'tileWidth': 300,
        'tileHeight': 9,
        'predictor': 1,
      },
    ],
  },
  'tca32int.tif': {
    'width': 10,
    'height': 8,
    'bigEndian': true,
    'images': <Map<String, Object>>[
      <String, Object>{
        'width': 10,
        'height': 8,
        'photometricType': TiffPhotometricType.blackIsZero,
        'compression': 1,
        'bitsPerSample': 32,
        'samplesPerPixel': 1,
        'imageType': TiffImageType.gray,
        'tiled': false,
        'tileWidth': 10,
        'tileHeight': 8,
        'predictor': 1,
      },
    ],
  },
};
