import 'package:image/image.dart';
import 'package:test/test.dart';

/// Two pixels, gray 10 with alpha 20 and gray 250 with alpha 100.
Image _image(Format format) {
  final image = Image(
      width: 2, height: 1, format: format, numChannels: 2, withPalette: true);
  image.palette!
    ..setRgba(0, 10, 0, 0, 20)
    ..setRgba(1, 250, 0, 0, 100);
  image.setPixelIndex(1, 0, 1);
  return image;
}

List<List<num>> _rgba(Image image) => [
      for (final p in image) [p.r, p.g, p.b, p.a]
    ];

const _expected = [
  [10, 10, 10, 20],
  [250, 250, 250, 100]
];

void main() {
  group('Grayscale+alpha palette', () {
    for (final format in [
      Format.uint1,
      Format.uint2,
      Format.uint4,
      Format.uint8,
      Format.uint16
    ]) {
      test('pixels of $format read gray and alpha', () {
        final image = _image(format);
        expect(_rgba(image), _expected);
        final p = image.getPixel(0, 0);
        expect([for (final c in Channel.values) p.getChannel(c)],
            [for (final c in Channel.values) c == Channel.alpha ? 20 : 10]);
      });
    }

    test('every palette type', () {
      for (final palette in <Palette>[
        PaletteUint8(2, 2),
        PaletteUint16(2, 2),
        PaletteUint32(2, 2),
        PaletteInt8(2, 2),
        PaletteInt16(2, 2),
        PaletteInt32(2, 2),
        PaletteFloat16(2, 2),
        PaletteFloat32(2, 2),
        PaletteFloat64(2, 2)
      ]) {
        List<num> entry() => [
              palette.getRed(1),
              palette.getGreen(1),
              palette.getBlue(1),
              palette.getAlpha(1)
            ];
        final reason = '${palette.runtimeType}';
        palette.setRgba(1, 5, 6, 7, 8);
        expect(entry(), [5, 5, 5, 8], reason: reason);
        palette.setRgb(1, 9, 6, 7);
        expect(entry(), [9, 9, 9, 8], reason: reason);
        palette
          ..setGreen(1, 1)
          ..setBlue(1, 2)
          ..setAlpha(1, 3);
        expect(entry(), [9, 9, 9, 3], reason: reason);
      }
    });

    test('convert keeps alpha', () {
      final image = _image(Format.uint8);
      expect(_rgba(image.convert(numChannels: 4)), _expected);
      final direct = image.convert(numChannels: 2);
      expect(_rgba(direct), _expected);
      expect(_rgba(direct.convert(withPalette: true)), _expected);
    });

    test('encoders keep gray and alpha', () {
      for (final format in [Format.uint4, Format.uint8]) {
        final image = _image(format);
        expect(_rgba(decodePng(encodePng(image))!), _expected);
        expect(_rgba(decodeWebP(encodeWebP(image))!), _expected);
        expect(_rgba(decodeTga(encodeTga(image))!), _expected);
        expect(_rgba(decodeBmp(encodeBmp(image))!), _expected);
        expect(_rgba(decodeTiff(encodeTiff(image))!), _expected);
      }
    });
  });
}
