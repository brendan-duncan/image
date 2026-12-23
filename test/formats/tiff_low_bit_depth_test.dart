import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  group('TIFF low bit depth', () {
    for (final (name, png, format, hasPalette) in [
      // Written by the Windows Imaging Component.
      ('wic_gray4_packbits', 'wic_gray4', Format.uint4, false),
      ('wic_palette1_deflate', 'wic_palette1', Format.uint1, true),
      ('wic_palette4_lzw', 'wic_palette4', Format.uint4, true),
      // Compressed by libtiff. The last tile of each row is mostly padding,
      // and the last strip is short.
      ('gray1_tiled', 'gray1_tiled', Format.uint1, false),
      ('gray2_tiled', 'gray2_tiled', Format.uint2, false),
      ('palette2_strips', 'palette2_strips', Format.uint2, true),
      ('rgb4_strips', 'rgb4_strips', Format.uint4, false),
    ]) {
      test(name, () {
        final image = decodeTiff(_read('$name.tif'))!;
        final expected = decodePng(_read('$png.png'))!;
        expect(image.format, format);
        expect(image.hasPalette, hasPalette);
        expect([image.width, image.height], [expected.width, expected.height]);
        for (final p in image) {
          final q = expected.getPixel(p.x, p.y);
          final reason = 'at ${p.x},${p.y}';
          expect(p.rNormalized, closeTo(q.rNormalized, 1e-6), reason: reason);
          if (image.numChannels == 3) {
            expect(p.gNormalized, closeTo(q.gNormalized, 1e-6), reason: reason);
            expect(p.bNormalized, closeTo(q.bNormalized, 1e-6), reason: reason);
          }
        }
      });
    }

    test('white is zero', () {
      final image =
          Image(width: 5, height: 1, format: Format.uint2, numChannels: 1);
      for (final p in image) {
        p.r = p.x % 4;
      }
      final bytes = encodeTiff(image);
      // Change PhotometricInterpretation (262) from 1 to 0.
      final data = ByteData.sublistView(bytes);
      final endian = bytes[0] == 0x49 ? Endian.little : Endian.big;
      var changed = 0;
      for (var i = 8; i + 12 <= bytes.length; ++i) {
        if (data.getUint16(i, endian) == 262 &&
            data.getUint16(i + 2, endian) == 3 &&
            data.getUint32(i + 4, endian) == 1) {
          data.setUint16(i + 8, 0, endian);
          ++changed;
        }
      }
      expect(changed, 1);
      expect(decodeTiff(bytes)!.map((p) => p.r), [3, 2, 1, 0, 3]);
    });
  });
}

Uint8List _read(String name) => File('test/_data/tiff/$name').readAsBytesSync();
