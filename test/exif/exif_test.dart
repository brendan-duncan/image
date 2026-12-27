import 'dart:typed_data';

import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  group('Exif', () {
    test('read does not crash on a corrupt IFD', () {
      // Issue #690: an IFD claiming more entries than the buffer can hold
      // raised a RangeError instead of being skipped.
      final corrupt = Uint8List.fromList([
        0x49, 0x49, // 'II' little-endian
        0x2a, 0x00, // 42
        0x08, 0x00, 0x00, 0x00, // IFD offset = 8
        0xff, 0xff, // numEntries = 65535, far more than the buffer holds
      ]);
      expect(() => ExifData().read(InputBuffer(corrupt)), returnsNormally);
    });

    test('write/read', () {
      final exif = ExifData();
      exif.imageIfd[0] = IfdValueShort(124);
      exif.imageIfd[1] = IfdValueLong(52141);
      exif.imageIfd[2] = IfdValueSShort(-42);
      exif.imageIfd[3] = IfdValueSLong(-42141);
      exif.imageIfd[4] = IfdValueRational(72, 1);
      exif.imageIfd[5] = IfdValueSRational(-50, 5);
      exif.imageIfd[6] = IfdValueAscii('this is an exif string');
      exif.imageIfd[7] = IfdValueUndefined.list([1, 2, 3, 4]);

      exif.imageIfd.sub['exif'][0] = IfdValueShort(124);
      exif.imageIfd.sub['exif'][1] = IfdValueLong(52141);
      exif.imageIfd.sub['exif'][2] = IfdValueSShort(-42);
      exif.imageIfd.sub['exif'][3] = IfdValueSLong(-42141);
      exif.imageIfd.sub['exif'][4] = IfdValueRational(72, 1);
      exif.imageIfd.sub['exif'][5] = IfdValueSRational(-50, 5);
      exif.imageIfd.sub['exif'][6] = IfdValueAscii('this is an exif string');
      exif.imageIfd.sub['exif'][7] = IfdValueUndefined.list([5, 6, 7, 8]);

      exif.thumbnailIfd[0] = IfdValueShort(124);
      exif.thumbnailIfd[1] = IfdValueLong(52141);
      exif.thumbnailIfd[2] = IfdValueSShort(-42);
      exif.thumbnailIfd[3] = IfdValueSLong(-42141);
      exif.thumbnailIfd[4] = IfdValueRational(72, 1);
      exif.thumbnailIfd[5] = IfdValueSRational(-50, 5);
      exif.thumbnailIfd[7] = IfdValueUndefined.list([9, 10, 11, 12]);

      final out = OutputBuffer();
      exif.write(out);

      final exif1 = ExifData();
      final input = InputBuffer(out.getBytes());
      exif1.read(input);
      final exif2 = exif1.clone();

      expect(exif2.imageIfd.values.length, equals(exif.imageIfd.values.length));
      for (int i = 0; i < exif2.imageIfd.values.length; ++i) {
        expect(exif2.imageIfd[i], equals(exif.imageIfd[i]));
      }
      expect(exif2.imageIfd.sub.keys.length, equals(1));
      expect(exif2.imageIfd.sub.keys.elementAt(0), equals('exif'));
      for (int i = 0; i < exif2.imageIfd.sub['exif'].values.length; ++i) {
        expect(
          exif2.imageIfd.sub['exif'][i],
          equals(exif.imageIfd.sub['exif'][i]),
        );
      }

      expect(
        exif2.thumbnailIfd.values.length,
        equals(exif.thumbnailIfd.values.length),
      );
      for (int i = 0; i < exif2.thumbnailIfd.values.length; ++i) {
        expect(exif2.thumbnailIfd[i], equals(exif.thumbnailIfd[i]));
      }
    });

    test('sub-directories end with a next IFD offset', () {
      final exif = ExifData();
      exif.exifIfd[0xA002] = IfdValueLong(3264);
      exif.exifIfd[0x9286] = IfdValueUndefined.list(List.filled(10, 0x41));
      final out = OutputBuffer();
      exif.write(out);
      final bytes = out.getBytes();

      // Header, IFD0 with 1 entry, then the EXIF IFD with 2 entries, its next
      // IFD offset and the 10 byte value.
      const exifIfd = 8 + 2 + 12 + 4;
      const next = exifIfd + 2 + 2 * 12;
      expect(bytes.length, next + 4 + 10);
      expect(exif.getDataSize(), bytes.length);
      expect(bytes.sublist(next, next + 4), [0, 0, 0, 0]);
      expect(bytes.sublist(next + 4), everyElement(0x41));

      final back = ExifData.fromInputBuffer(InputBuffer(bytes));
      expect(back.exifIfd[0xA002]!.toInt(), 3264);
      expect(back.exifIfd[0x9286]!.toData(), List.filled(10, 0x41));
    });
    test('signed byte values are read from their own offset', () {
      final image = Image(width: 4, height: 4);
      image.exif.imageIfd[0x9999] = IfdValueSByte(-3);
      image.exif.imageIfd[0x999a] = IfdValueSByte.list([1, -2, 3, -4, 5]);

      for (final bytes in [encodeJpg(image), encodePng(image)]) {
        final ifd = decodeImage(bytes)!.exif.imageIfd;
        expect(ifd[0x9999]!.toInt(), -3);
        expect([for (var i = 0; i < 5; i++) ifd[0x999a]!.toInt(i)],
            [1, -2, 3, -4, 5]);
      }
    });

    test('GPS coordinates are read as degrees, minutes and seconds', () {
      final gps = ExifData().gpsIfd;
      gps[0x0002] = IfdValueRational.list(
          [Rational(43, 1), Rational(28, 1), Rational(281400000, 100000000)]);
      gps[0x0004] =
          IfdValueRational.list([Rational(11, 1), Rational(5307, 100)]);
      expect(gps.gpsLatitude, closeTo(43.467448, 1e-6));
      expect(gps.gpsLongitude, closeTo(11.8845, 1e-6));

      // Written by older versions of this package.
      gps[0x0002] = IfdValueDouble(43.467448);
      expect(gps.gpsLatitude, 43.467448);
    });

    test('GPS coordinates are written as degrees, minutes and seconds', () {
      final image = Image(width: 4, height: 4);
      for (final (latitude, longitude) in [
        (52.520008, 13.404954),
        (-33.8567844, 151.2152967),
        (40.7127753, -74.0059728),
        (-0.00001, -179.9999999),
        (59.99999999999, 0.0),
        (90.0, 180.0),
      ]) {
        image.exif.gpsIfd
            .setGpsLocation(latitude: latitude, longitude: longitude);
        final gps = decodeJpg(encodeJpg(image))!.exif.gpsIfd;

        expect(gps.gpsLatitude, closeTo(latitude.abs(), 1e-9));
        expect(gps.gpsLatitudeRef, latitude < 0 ? 'S' : 'N');
        expect(gps.gpsLongitude, closeTo(longitude.abs(), 1e-9));
        expect(gps.gpsLongitudeRef, longitude < 0 ? 'W' : 'E');
        for (final tag in [0x0002, 0x0004]) {
          expect(gps[tag]!.type, IfdValueType.rational);
          expect(gps[tag]!.length, 3);
          expect(gps[tag]!.toDouble(1), lessThan(60));
          expect(gps[tag]!.toDouble(2), lessThan(60));
        }
      }

      image.exif.gpsIfd.gpsLatitude = -33.5;
      expect(image.exif.gpsIfd.gpsLatitude, -33.5);
      image.exif.gpsIfd.gpsLatitude = null;
      expect(image.exif.gpsIfd.hasGPSLatitude, isFalse);
    });
  });
}
