import 'dart:typed_data';

import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  group('PNG EXIF', () {
    Image withExif(Image image) => image
      ..exif.imageIfd['Make'] = 'Camera'
      ..exif.imageIfd.orientation = 6
      ..exif.exifIfd['ISOSpeed'] = 200
      ..exif.gpsIfd[1] = IfdValueAscii('N');

    int count(Uint8List png, String chunk) =>
        chunk.allMatches(String.fromCharCodes(png)).length;

    void expectExif(Image image) {
      expect(image.exif.imageIfd['Make'].toString(), 'Camera');
      expect(image.exif.imageIfd.orientation, 6);
      expect(image.exif.exifIfd['ISOSpeed']?.toInt(), 200);
      expect(image.exif.gpsIfd[1].toString(), 'N');
    }

    test('round trip', () {
      final png = encodePng(withExif(Image(width: 3, height: 2)));
      final image = decodePng(png)!;
      expectExif(image);
      // The orientation isn't applied while decoding.
      expect([image.width, image.height], [3, 2]);
      final decoder = PngDecoder()..startDecode(png);
      expect(decoder.info.exif, isNotNull);
      expectExif(decoder.decodeFrame(0)!);
    });

    test('no chunk without EXIF', () {
      final image = Image(width: 1, height: 1);
      expect(count(encodePng(image), 'eXIf'), 0);
      image.exif.imageIfd; // Creates an empty directory.
      final png = encodePng(image);
      expect(count(png, 'eXIf'), 0);
      expect(decodePng(png)!.hasExif, isFalse);
    });

    test('animation writes it once', () {
      for (final palette in [false, true]) {
        Image frame() => Image(width: 4, height: 4, withPalette: palette);
        final image = withExif(frame())..addFrame(withExif(frame()));
        final png = encodePng(image);
        expect(count(png, 'eXIf'), 1);
        final decoded = decodePng(png)!;
        expect(decoded.numFrames, 2);
        expectExif(decoded);
      }
    });

    test('invalid EXIF is ignored', () {
      final png = encodePng(withExif(Image(width: 1, height: 1)));
      final start = String.fromCharCodes(png).indexOf('eXIf') + 4;
      final end = String.fromCharCodes(png).indexOf('IDAT') - 8;
      // Every byte of the chunk set to a few values, one at a time.
      for (var i = start; i < end; ++i) {
        for (final v in [0, 0x49, 0xff]) {
          final bad = Uint8List.fromList(png)..[i] = v;
          expect(decodePng(bad)?.width, 1);
        }
      }
      // A chunk too short for a TIFF header.
      final short = Uint8List.fromList([
        ...png.sublist(0, start - 8),
        ...[0, 0, 0, 1, 0x65, 0x58, 0x49, 0x66, 0, 0, 0, 0, 0],
        ...png.sublist(end + 4),
      ]);
      expect(decodePng(short)?.width, 1);
    });
  });
}
