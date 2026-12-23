import 'package:image/image.dart';
import 'package:test/test.dart';

const _filters = [
  Interpolation.linear,
  Interpolation.cubic,
  Interpolation.lanczos
];

Image _pattern(int width, int height,
    {int numChannels = 3, Format format = Format.uint8}) {
  final image = Image(
      width: width, height: height, numChannels: numChannels, format: format);
  for (final p in image) {
    for (var c = 0; c < numChannels; ++c) {
      final v = (p.x * 71 + p.y * 19 + p.x * p.y * 13 + c * 37) % 256 / 255;
      p[c] = image.formatType == FormatType.float
          ? v
          : (v * image.maxChannelValue).round();
    }
  }
  return image;
}

void _expectClose(Image actual, Image expected, num tolerance, String reason) {
  expect([actual.width, actual.height], [expected.width, expected.height]);
  for (final p in actual) {
    final q = expected.getPixel(p.x, p.y);
    for (var c = 0; c < p.length; ++c) {
      expect(p[c], closeTo(q[c], tolerance),
          reason: '$reason: channel $c at ${p.x},${p.y}');
    }
  }
}

void main() {
  group('Transform resize filters', () {
    test('match Pillow when shrinking', () {
      const expected = {
        Interpolation.linear: [
          88,
          115,
          112,
          118,
          120,
          112,
          130,
          123,
          110,
          136,
          125,
          138,
          113,
          104,
          117,
          113,
          121,
          122,
          120,
          128
        ],
        Interpolation.cubic: [
          84,
          119,
          110,
          121,
          117,
          111,
          133,
          122,
          106,
          138,
          123,
          139,
          115,
          101,
          117,
          115,
          121,
          119,
          124,
          127
        ],
        Interpolation.lanczos: [
          84,
          120,
          108,
          125,
          116,
          113,
          137,
          120,
          102,
          137,
          121,
          138,
          119,
          101,
          116,
          119,
          118,
          117,
          130,
          126
        ],
      };
      final src = _pattern(12, 9, numChannels: 1);
      expected.forEach((interpolation, values) {
        final dst =
            copyResize(src, width: 5, height: 4, interpolation: interpolation);
        final actual = dst.getBytes();
        for (var i = 0; i < values.length; ++i) {
          // Pillow rounds between the two passes.
          expect(actual[i], closeTo(values[i], 1),
              reason: '${interpolation.name} at $i');
        }
      });
    });

    for (final interpolation in _filters) {
      final name = interpolation.name;

      test('$name keeps thin lines when shrinking', () {
        // Wherever the line is, it contributes the same amount.
        for (var x = 16; x < 48; ++x) {
          final src = Image(width: 64, height: 8, format: Format.float32);
          for (var y = 0; y < 8; ++y) {
            src.setPixelRgb(x, y, 1, 1, 1);
          }
          final dst = copyResize(src,
              width: 8, height: 1, interpolation: interpolation);
          final total = dst.fold<num>(0, (sum, p) => sum + p.r);
          expect(total, closeTo(1 / 8, 0.005), reason: 'line at $x');
        }
      });

      test('$name gives the same result in every format', () {
        final expected = copyResize(_pattern(13, 11, format: Format.float64),
            width: 5, height: 4, interpolation: interpolation);
        for (final format in [
          Format.uint8,
          Format.uint16,
          Format.uint32,
          Format.float32
        ]) {
          final src = _pattern(13, 11, format: format);
          final dst = copyResize(src,
              width: 5, height: 4, interpolation: interpolation);
          expect(dst.format, format);
          final scale =
              dst.formatType == FormatType.float ? 1 : dst.maxChannelValue;
          for (final p in dst) {
            final q = expected.getPixel(p.x, p.y);
            for (var c = 0; c < 3; ++c) {
              expect(p[c] / scale, closeTo(q[c].clamp(0, 1), 1.01 / 255),
                  skip: scale == 1 && (q[c] < 0 || q[c] > 1),
                  reason: '$format at ${p.x},${p.y}');
            }
          }
          final inPlace =
              resize(src, width: 5, height: 4, interpolation: interpolation);
          _expectClose(inPlace, dst, 0, '$format resize');
        }
      });

      test('$name keeps a solid color in every format', () {
        for (final format in Format.values) {
          final src = Image(width: 9, height: 7, format: format);
          final color = src.formatType == FormatType.float ? 0.5 : 1;
          for (final p in src) {
            p.setRgb(color, color, color);
          }
          final dst = copyResize(src,
              width: 4, height: 3, interpolation: interpolation);
          for (final p in dst) {
            expect(p.r, closeTo(color, 1e-6), reason: '$format');
          }
        }
      });

      test('$name ignores the color of transparent pixels', () {
        for (final format in [Format.uint8, Format.uint16, Format.float32]) {
          final src =
              Image(width: 16, height: 16, numChannels: 4, format: format);
          final high = src.maxChannelValue;
          for (final p in src) {
            if ((p.x + p.y) % 3 == 0) {
              p.setRgba(high, 0, 0, high);
            } else {
              p.setRgba(0, high, high, 0);
            }
          }
          final dst = copyResize(src,
              width: 5, height: 5, interpolation: interpolation);
          for (final p in dst) {
            if (p.a > 0) {
              expect([
                p.r,
                p.g,
                p.b
              ], [
                closeTo(high, high * 1e-6),
                closeTo(0, high * 1e-6),
                closeTo(0, high * 1e-6)
              ]);
            }
          }
        }
      });

      test('$name applies the EXIF orientation', () {
        for (var orientation = 1; orientation <= 8; ++orientation) {
          final src = _pattern(17, 12, numChannels: 4);
          src.exif.imageIfd.orientation = orientation;
          final baked = bakeOrientation(src);
          final expected = copyResize(baked,
              width: 5, height: 6, interpolation: interpolation);
          final dst = copyResize(src,
              width: 5, height: 6, interpolation: interpolation);
          _expectClose(dst, expected, 0, 'orientation $orientation');
        }
      });

      test('$name copyResizeCropSquare is a resize and a crop', () {
        for (final (w, h) in [(40, 24), (24, 40)]) {
          final src = _pattern(w, h);
          final dst =
              copyResizeCropSquare(src, size: 8, interpolation: interpolation);
          final full = copyResize(src,
              width: w * 8 ~/ 24,
              height: h * 8 ~/ 24,
              interpolation: interpolation);
          final expected = copyCrop(full,
              x: (full.width - 8) ~/ 2,
              y: (full.height - 8) ~/ 2,
              width: 8,
              height: 8);
          _expectClose(dst, expected, 1, '${w}x$h');
        }
      });
    }

    test('lanczos enlarges', () {
      final src = Image(width: 4, height: 4)..clear(ColorRgb8(10, 200, 90));
      final dst = copyResize(src,
          width: 11, height: 9, interpolation: Interpolation.lanczos);
      expect([dst.width, dst.height], [11, 9]);
      for (final p in dst) {
        expect([p.r, p.g, p.b], [10, 200, 90]);
      }
    });
  });
}
