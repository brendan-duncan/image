import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  test('quantize and ditherImage keep a gradient in every format', () {
    final functions = <String, Image Function(Image)>{
      for (final method in QuantizeMethod.values)
        method.name: (image) =>
            quantize(image, numberOfColors: 4, method: method),
      'ditherImage': ditherImage,
      'ditherImage bayer': (image) =>
          ditherImage(image, kernel: DitherKernel.bayer4x4),
      'ditherImageBayer': ditherImageBayer,
    };
    for (final format in Format.values) {
      for (var numChannels = 1; numChannels <= 4; ++numChannels) {
        final image = Image(
            width: 4, height: 4, format: format, numChannels: numChannels);
        final max = image.maxChannelValue;
        for (final p in image) {
          for (var c = 0; c < numChannels; ++c) {
            p[c] = max * (p.y * 4 + p.x) / 15;
          }
          if (numChannels.isEven) {
            p[numChannels - 1] = max;
          }
        }

        for (final MapEntry(key: name, value: function) in functions.entries) {
          final result = function(image.clone());

          final values = [for (final p in result) p.rNormalized]..sort();
          final reason = '$name, $format, $numChannels channels';
          expect(values.first, lessThan(0.4), reason: reason);
          expect(values.last, greaterThan(0.6), reason: reason);
        }
      }
    }
  });
}
