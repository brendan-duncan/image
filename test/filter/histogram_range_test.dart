import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  final functions = <String, Image Function(Image, HistogramEqualizeMode)>{
    'histogramEqualization': (image, mode) =>
        histogramEqualization(image, mode: mode),
    'histogramStretch': (image, mode) => histogramStretch(image, mode: mode),
  };

  // A gray gradient from a quarter to three quarters of the range.
  Image gradient(Format format) {
    final image = Image(width: 16, height: 1, format: format);
    final max = image.maxChannelValue;
    for (final p in image) {
      final v = max * (0.25 + p.x / 30);
      p.setRgb(v, v, v);
    }
    return image;
  }

  test('histogram filters spread a gradient in every format', () {
    for (final format in [
      Format.uint8,
      Format.uint16,
      Format.uint32,
      Format.int8,
      Format.int16,
      Format.int32,
    ]) {
      for (final MapEntry(key: name, value: function) in functions.entries) {
        for (final mode in HistogramEqualizeMode.values) {
          final result = function(gradient(format), mode);

          final max = result.maxChannelValue;
          final reason = '$name, $format, $mode';
          expect(result.getPixel(0, 0).r / max, lessThan(0.1), reason: reason);
          expect(result.getPixel(15, 0).r / max, greaterThan(0.9),
              reason: reason);
        }
      }
    }
  });

  test('histogram filters accept negative values', () {
    for (final format in [Format.int8, Format.int16, Format.int32]) {
      for (final MapEntry(key: name, value: function) in functions.entries) {
        for (final mode in HistogramEqualizeMode.values) {
          final image = gradient(format)
            ..setPixelRgb(0, 0, -5, -5, -5)
            // The lightness of this one is 0.
            ..setPixelRgb(1, 0, -5, 5, 0);

          expect(() => function(image, mode), returnsNormally,
              reason: '$name, $format, $mode');
        }
      }
    }
  });
}
