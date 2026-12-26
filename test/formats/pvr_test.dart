import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

// Known dimensions of the test textures, so a decoder regression that changes
// the reported size is caught.
const _expectedSize = <String, List<int>>{
  'AI88.pvr': [256, 256],
  'apple_4bpp.pvr': [256, 256],
  'globe.pvr': [128, 128],
  'I8.pvr': [256, 256],
  'RGB565.pvr': [256, 256],
  'RGB888.pvr': [256, 256],
  'RGBA4444.pvr': [256, 256],
  'RGBA5551.pvr': [256, 256],
  'RGBA8888.pvr': [256, 256],
};

void main() {
  group('Format', () {
    group('pvrtc', () {
      test('PVRTC in a view of a larger buffer', () {
        final image = Image(width: 64, height: 64, numChannels: 4);
        for (final p in image) {
          p.setRgba(p.x * 4, p.y * 4, 100, 255);
        }
        final file = PvrEncoder(format: PvrFormat.rgba4).encode(image);
        final buffer = Uint8List(file.length + 1000)
          ..fillRange(0, 500, 0x5a)
          ..setAll(501, file);
        final view = Uint8List.sublistView(buffer, 501, 501 + file.length);
        final decoded = decodePvr(file)!;
        expect(decodePvr(view)!.toUint8List(), equals(decoded.toUint8List()));
        // The header isn't part of the pixels.
        var difference = 0.0;
        for (final p in decoded) {
          final q = image.getPixel(p.x, p.y);
          difference += (p.r - q.r).abs() + (p.g - q.g).abs();
        }
        expect(difference / (64 * 64 * 2), lessThan(10));
      });

      test('PVRTC RGB round trip', () {
        final image = Image(width: 64, height: 64);
        for (final p in image) {
          p.setRgb(p.x * 4, p.y * 4, 100);
        }
        final file = PvrEncoder(format: PvrFormat.rgb4).encode(image);
        var difference = 0.0;
        for (final p in decodePvr(file)!) {
          final q = image.getPixel(p.x, p.y);
          difference += (p.r - q.r).abs() + (p.g - q.g).abs();
        }
        expect(difference / (64 * 64 * 2), lessThan(10));
      });

      test('globe', () {
        final bytes = File('test/_data/pvr/globe.pvr').readAsBytesSync();
        final image = PvrDecoder().decode(bytes)!;
        File('$testOutputPath/pvr/globe.pvr.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(encodePng(image));

        // globe.pvr is a 128x128 texture.
        expect(image.width, equals(128));
        expect(image.height, equals(128));
      });

      group('decode', () {
        final dir = Directory('test/_data/pvr');
        final files = dir.listSync();
        for (var f in files.whereType<File>()) {
          if (!f.path.endsWith('.pvr')) {
            continue;
          }
          final name = f.uri.pathSegments.last;
          test(name, () {
            final bytes = f.readAsBytesSync();
            final img = PvrDecoder().decode(bytes)!;
            File('$testOutputPath/pvr/$name.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(encodePng(img));

            // The decoded texture has the expected dimensions.
            final size = _expectedSize[name];
            if (size != null) {
              expect(img.width, equals(size[0]), reason: '$name width');
              expect(img.height, equals(size[1]), reason: '$name height');
            }

            // Decoding is deterministic: a second decode yields the same data.
            final img2 = PvrDecoder().decode(bytes)!;
            expect(hashImage(img2), equals(hashImage(img)),
                reason: '$name re-decode');
          });
        }
      });
    });
  });
}
