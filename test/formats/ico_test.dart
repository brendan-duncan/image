import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

// decodeImageLargest returns the biggest icon stored in each .ico file.
const _expectedLargest = <String, List<int>>{
  'microsoft-favicon.ico': [128, 128],
  'orf-favicon.ico': [64, 64],
  'wikipedia-favicon.ico': [48, 48],
};

void main() {
  group('Format', () {
    group('ico', () {
      test('encodePng writes the largest size', () {
        final sizes = [16, 48, 32]
            .map((s) => Image(width: s, height: s)..clear(ColorRgb8(s, 0, 0)))
            .toList();
        final icon = decodeIco(IcoEncoder().encodeImages(sizes))!;
        expect(icon.numFrames, 3);
        final png = decodePng(encodePng(icon))!;
        expect([png.numFrames, png.width, png.getPixel(0, 0).r], [1, 48, 48]);

        // Frames of one size are still an animation.
        final animation = Image(width: 8, height: 8)
          ..addFrame(Image(width: 8, height: 8));
        expect(decodePng(encodePng(animation))!.numFrames, 2);
      });

      test('encode palette', () async {
        var img = await decodePngFile('test/_data/png/buck_8.png');
        img = copyResize(img!, width: 256);
        img = vignette(img);
        final ico = IcoEncoder().encode(img);
        File('$testOutputPath/ico/buck_8.ico')
          ..createSync(recursive: true)
          ..writeAsBytesSync(ico);

        // The encoded ICO decodes back to the same dimensions.
        final decoded = IcoDecoder().decodeImageLargest(ico);
        expect(decoded, isNotNull);
        expect(decoded!.width, equals(img.width));
        expect(decoded.height, equals(img.height));
      });

      test('encode', () {
        final image = Image(width: 64, height: 64)
          ..clear(ColorRgb8(100, 200, 255));

        // Encode the image to ICO
        final ico = IcoEncoder().encode(image);
        File('$testOutputPath/ico/encode.ico')
          ..createSync(recursive: true)
          ..writeAsBytesSync(ico);

        // A solid image round-trips through ICO with its size and color.
        final decoded = IcoDecoder().decodeImageLargest(ico)!;
        expect(decoded.width, equals(64));
        expect(decoded.height, equals(64));
        final p = decoded.getPixel(0, 0);
        expect([p.r, p.g, p.b], equals([100, 200, 255]));

        final image2 = Image(width: 64, height: 64)
          ..clear(ColorRgb8(100, 255, 200));

        final ico2 = IcoEncoder().encodeImages([image, image2]);
        File('$testOutputPath/ico/encode2.ico')
          ..createSync(recursive: true)
          ..writeAsBytesSync(ico2);
        // A multi-image ICO still decodes to one of its 64x64 entries.
        final decoded2 = IcoDecoder().decodeImageLargest(ico2)!;
        expect(decoded2.width, equals(64));
        expect(decoded2.height, equals(64));

        final image3 = Image(width: 32, height: 64)
          ..clear(ColorRgb8(255, 100, 200));

        final ico3 = IcoEncoder().encodeImages([image, image2, image3]);
        File('$testOutputPath/ico/encode3.ico')
          ..createSync(recursive: true)
          ..writeAsBytesSync(ico3);
        expect(IcoDecoder().decodeImageLargest(ico3), isNotNull);
      });

      test('decode transparency mask', () {
        // A 24 bit icon of 2x3 pixels, where only the top left one is
        // transparent. The rows are stored from bottom to top, or from top to
        // bottom if the height is negative.
        Uint8List icon({required bool topDown}) {
          final color = [
            [1, 2, 3, 4, 5, 6, 0, 0], // top
            [11, 12, 13, 14, 15, 16, 0, 0],
            [21, 22, 23, 24, 25, 26, 0, 0], // bottom
          ];
          final mask = [
            [0x80, 0, 0, 0],
            [0, 0, 0, 0],
            [0, 0, 0, 0],
          ];
          final height = ByteData(4)
            ..setInt32(0, topDown ? -6 : 6, Endian.little);
          final dib = [
            40, 0, 0, 0, 2, 0, 0, 0, ...height.buffer.asUint8List(), //
            1, 0, 24, 0, ...List.filled(24, 0),
            for (final row in topDown ? color : color.reversed) ...row,
            for (final row in topDown ? mask : mask.reversed) ...row,
          ];
          return Uint8List.fromList([
            0, 0, 1, 0, 1, 0, //
            2, 3, 0, 0, 1, 0, 24, 0, dib.length, 0, 0, 0, 22, 0, 0, 0,
            ...dib,
          ]);
        }

        for (final topDown in [false, true]) {
          final image = decodeIco(icon(topDown: topDown))!;
          expect([image.width, image.height], [2, 3]);
          expect([
            for (final p in image) [p.b, p.a]
          ], [
            [1, 0], [4, 255], //
            [11, 255], [14, 255],
            [21, 255], [24, 255],
          ], reason: 'topDown: $topDown');
        }
      });

      final dir = Directory('test/_data/ico');
      if (!dir.existsSync()) {
        return;
      }

      for (final file in dir.listSync().whereType<File>()) {
        if (!file.path.endsWith('.ico')) {
          continue;
        }

        final name = file.uri.pathSegments.last;
        test('decode $name', () {
          final bytes = file.readAsBytesSync();
          final image = IcoDecoder().decodeImageLargest(bytes)!;
          final i8 = image.convert(format: Format.uint8);
          File('$testOutputPath/ico/$name.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(encodePng(i8));

          // The largest stored icon has the expected dimensions.
          final size = _expectedLargest[name];
          if (size != null) {
            expect(image.width, equals(size[0]), reason: '$name width');
            expect(image.height, equals(size[1]), reason: '$name height');
          }
        });
      }
    });
  });
}
