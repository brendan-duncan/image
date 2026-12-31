import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  test('pixel channel setters clamp to the range of integer formats', () {
    const min = {
      Format.int8: -0x80,
      Format.int16: -0x8000,
      Format.int32: -0x80000000,
    };
    for (final format in Format.values) {
      final image = Image(width: 1, height: 1, format: format, numChannels: 4);
      if (image.formatType == FormatType.float) {
        continue;
      }
      final lo = min[format] ?? 0;
      final hi = image.maxChannelValue;
      final p = image.getPixel(0, 0)
        ..r = hi + 1
        ..g = lo - 1
        ..b = hi * 1.5
        ..a = hi + 1;
      expect([p.r, p.g, p.b, p.a], [hi, lo, hi, hi], reason: '$format');

      p
        ..[0] = lo - 1
        ..[1] = hi + 1;
      expect([p.r, p.g], [lo, hi], reason: '$format');
    }
  });

  test('filters give 16 and 32 bit images the same colors as 8 bit', () {
    final filters = <String, Image Function(Image)>{
      'colorOffset': (image) => colorOffset(image, red: 60, green: -60),
      'sepia': sepia,
      'bleachBypass': bleachBypass,
      'dotScreen': dotScreen,
      'colorHalftone': colorHalftone,
    };
    final source = Image(width: 16, height: 16);
    for (final p in source) {
      p.setRgb(p.x * 17, p.y * 17, (p.x + p.y) * 8);
    }
    for (final MapEntry(key: name, value: filter) in filters.entries) {
      final expected = filter(source.clone());
      for (final format in [Format.uint16, Format.uint32]) {
        final actual = filter(source.convert(format: format))
            .convert(format: Format.uint8);
        for (final p in actual) {
          final e = expected.getPixel(p.x, p.y);
          final reason = '$name $format (${p.x}, ${p.y})';
          expect(p.r, closeTo(e.r, 1), reason: reason);
          expect(p.g, closeTo(e.g, 1), reason: reason);
          expect(p.b, closeTo(e.b, 1), reason: reason);
        }
      }
    }
  });
}
