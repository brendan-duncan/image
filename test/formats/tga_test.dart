import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

// Known dimensions of the test files, so a decoder regression that changes
// the reported size is caught.
const _expectedSize = <String, List<int>>{
  'buck_16.tga': [300, 186],
  'buck_16_rle.tga': [300, 186],
  'buck_24.tga': [300, 186],
  'buck_24_rle.tga': [300, 186],
  'buck_32.tga': [300, 186],
  'buck_32_rle.tga': [300, 186],
  'buck_8p.tga': [300, 186],
  'globe.tga': [128, 128],
};

void main() {
  group('Format', () {
    final dir = Directory('test/_data/tga');
    if (!dir.existsSync()) {
      return;
    }
    final files = dir.listSync();

    group('tga', () {
      for (final f in files.whereType<File>()) {
        if (!f.path.endsWith('.tga')) {
          continue;
        }

        final name = f.uri.pathSegments.last;
        test(name, () {
          final bytes = f.readAsBytesSync();
          final image = TgaDecoder().decode(bytes);
          expect(image, isNotNull);

          encodePngFile('$testOutputPath/tga/$name.png', image!);
          encodeTgaFile('$testOutputPath/tga/$name.tga', image);

          // The decoded image has the expected dimensions.
          final size = _expectedSize[name];
          if (size != null) {
            expect(image.width, equals(size[0]), reason: '$name width');
            expect(image.height, equals(size[1]), reason: '$name height');
          }

          // TGA is lossless: decode -> encode -> decode preserves every pixel
          // value. A paletted source may re-encode as direct color, so the
          // materialized pixels are compared rather than the palette
          // representation.
          final reDecoded = TgaDecoder().decode(TgaEncoder().encode(image));
          expect(reDecoded, isNotNull);
          final nc = image.numChannels;
          testImageEquals(
            reDecoded!.convert(format: Format.uint8, numChannels: nc),
            image.convert(format: Format.uint8, numChannels: nc),
          );
        });
      }
    });

    test('decodes all TGA image origins', () {
      const colors = [
        [255, 0, 0],
        [0, 255, 0],
        [0, 0, 255],
        [255, 255, 255],
      ];
      for (final imageType in [2, 10]) {
        for (final descriptor in [0, 16, 32, 48]) {
          final bytes = List<int>.filled(18, 0, growable: true)
            ..[2] = imageType
            ..[12] = 2
            ..[14] = 2
            ..[16] = 24
            ..[17] = descriptor;
          if (imageType == 10) {
            bytes.add(3);
          }
          final ys = descriptor & 32 == 0 ? [1, 0] : [0, 1];
          final xs = descriptor & 16 == 0 ? [0, 1] : [1, 0];
          for (final y in ys) {
            for (final x in xs) {
              final color = colors[y * 2 + x];
              bytes.addAll([color[2], color[1], color[0]]);
            }
          }
          final image = decodeTga(Uint8List.fromList(bytes))!;
          for (var y = 0; y < 2; ++y) {
            for (var x = 0; x < 2; ++x) {
              final pixel = image.getPixel(x, y);
              expect([pixel.r, pixel.g, pixel.b], colors[y * 2 + x],
                  reason:
                      'imageType=$imageType descriptor=$descriptor x=$x y=$y');
            }
          }
        }
      }
    });

    test('decodes 16-bit palettes', () {
      const colors = [
        [248, 0, 0],
        [0, 248, 0],
        [0, 0, 248],
        [248, 128, 8],
      ];
      for (final isRle in [false, true]) {
        final header = Uint8List(18)
          ..[1] = 1
          ..[2] = isRle ? 9 : 1
          ..[5] = colors.length
          ..[7] = 16
          ..[12] = 4
          ..[14] = 1
          ..[16] = 8;
        final image = decodeTga(Uint8List.fromList([
          ...header,
          ...[0x00, 0x7c], // red
          ...[0xe0, 0x03], // green
          ...[0x1f, 0x00], // blue
          ...[0x01, 0x7e], // orange
          if (isRle) 0x03, // 4 literal pixels
          ...[3, 2, 1, 0],
        ]))!;
        for (final p in image) {
          expect([p.r, p.g, p.b, p.a], [...colors[3 - p.x], 255],
              reason: 'isRle=$isRle x=${p.x}');
        }
      }
    });

    test('decodes grayscale and grayscale+alpha', () {
      // The gray and alpha of the pixels, from the bottom row to the top row.
      const pixels = [
        [10, 0],
        [20, 60],
        [20, 60],
        [20, 60],
        [250, 255],
        [0, 128],
      ];
      for (final hasAlpha in [false, true]) {
        List<int> data(int i) => pixels[i].sublist(0, hasAlpha ? 2 : 1);
        for (final isRle in [false, true]) {
          final header = Uint8List(18)
            ..[2] = isRle ? 11 : 3
            ..[12] = 3
            ..[14] = 2
            ..[16] = hasAlpha ? 16 : 8
            ..[17] = hasAlpha ? 8 : 0;
          final image = decodeImage(Uint8List.fromList([
            ...header,
            if (isRle) ...[
              0x00, // 1 literal pixel
              ...data(0),
              0x82, // 3 equal pixels, over the end of the row
              ...data(1),
              0x01, // 2 literal pixels
              ...data(4),
              ...data(5),
            ] else
              for (var i = 0; i < pixels.length; ++i) ...data(i),
          ]))!;
          final reason = 'hasAlpha=$hasAlpha isRle=$isRle';
          expect(image.numChannels, hasAlpha ? 2 : 1, reason: reason);
          for (final p in image) {
            final [l, a] = pixels[(1 - p.y) * 3 + p.x];
            expect([p.luminance, p.a], [l, hasAlpha ? a : 255],
                reason: '$reason x=${p.x} y=${p.y}');
          }
        }
      }
    });

    test('grayscale and grayscale+alpha round trip', () {
      for (final nc in [1, 2]) {
        final img = Image(width: 4, height: 2, numChannels: nc);
        for (final p in img) {
          p
            ..r = p.x * 60 + p.y
            ..a = 255 - p.x * 50;
        }
        final back = decodeTga(encodeTga(img))!;
        for (final p in back) {
          final v = p.x * 60 + p.y;
          expect([p.r, p.g, p.b], equals([v, v, v]));
          expect(p.a, equals(nc == 2 ? 255 - p.x * 50 : 255));
        }
      }
    });
  });
}
