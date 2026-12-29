import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

// Known dimensions of the composited test files, so a decoder regression that
// changes the reported size is caught.
const _expectedSize = <String, List<int>>{
  'index should be less than.psd': [512, 672],
  'index should be less than_2.psd': [1280, 1680],
  'psd1.psd': [32, 32],
  'psd2.psd': [32, 32],
  'psd3.psd': [32, 32],
  'psd4.psd': [32, 32],
  'psd5.psd': [32, 32],
  'psd6.psd': [200, 100],
  'rectangles.psd': [375, 478],
  'rle_crash.psd': [619, 568],
  'Unsupported compression.psd': [1280, 1680],
};

// A 2x1 uncompressed PSD with no layers, where both pixels have the same
// [samples], one byte for each channel.
Uint8List _flatPsd(int colorMode, List<int> samples) => Uint8List.fromList([
      ...'8BPS'.codeUnits,
      ...[0, 1, 0, 0, 0, 0, 0, 0],
      ...[0, samples.length],
      ...[0, 0, 0, 1, 0, 0, 0, 2],
      ...[0, 8, 0, colorMode],
      ...[0, 0, 0, 0], // color mode data
      ...[0, 0, 0, 0], // image resources
      ...[0, 0, 0, 8, 0, 0, 0, 0, 0, 0, 0, 0], // layers and masks
      ...[0, 0], // no compression
      for (final sample in samples) ...[sample, sample],
    ]);

void main() {
  group('Format', () {
    final dir = Directory('test/_data/psd');
    final files = dir.listSync();

    group('psd', () {
      for (final f in files.whereType<File>()) {
        if (!f.path.endsWith('.psd')) {
          continue;
        }

        final name = f.uri.pathSegments.last;
        test(name, () {
          final decoder = PsdDecoder();
          final psd = decoder.decode(f.readAsBytesSync());
          expect(psd, isNotNull);
          final image = psd!;

          // The decoded composite has the expected dimensions.
          final size = _expectedSize[name];
          if (size != null) {
            expect(image.width, equals(size[0]), reason: '$name width');
            expect(image.height, equals(size[1]), reason: '$name height');
          }

          File('$testOutputPath/psd/$name.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(encodePng(image));

          var li = 0;
          for (final layer in decoder.info!.layers) {
            final layerImg = layer.layerImage;
            if (layerImg != null) {
              File('$testOutputPath/psd/${name}_${li}_${layer.name}.png')
                ..createSync(recursive: true)
                ..writeAsBytesSync(encodePng(layerImg));
            }
            ++li;
          }
        });
      }

      test('grayscale with alpha', () {
        // 100 at half alpha, blended against white.
        final image = decodePsd(_flatPsd(1, [177, 128]))!;
        expect(image.getPixel(0, 0), equals([99, 128]));
      });

      test('grayscale with alpha and an extra channel', () {
        final image = decodePsd(_flatPsd(1, [177, 128, 50]))!;
        expect(image.getPixel(0, 0), equals([99, 128]));
      });

      // CMYK samples are inverted, 255 is no ink.
      test('CMYK', () {
        final image = decodePsd(_flatPsd(4, [255, 0, 0, 255]))!;
        expect(image.getPixel(0, 0), equals([255, 0, 0, 255]));
      });

      test('CMYK with alpha', () {
        final image = decodePsd(_flatPsd(4, [255, 0, 0, 255, 128]))!;
        expect(image.numChannels, equals(4));
        expect(image.getPixel(0, 0), equals([255, 0, 0, 128]));
      });
    });
  });
}
