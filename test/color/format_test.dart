import 'package:image/image.dart';
import 'package:test/test.dart';

const _intFormats = [
  Format.uint1,
  Format.uint2,
  Format.uint4,
  Format.uint8,
  Format.uint16,
  Format.uint32,
  Format.int8,
  Format.int16,
  Format.int32,
];

const _floatFormats = [Format.float16, Format.float32, Format.float64];

bool _isSigned(Format f) =>
    f == Format.int8 || f == Format.int16 || f == Format.int32;

int _min(Format f) => _isSigned(f) ? -formatMaxValue[f]! - 1 : 0;

// 0, the extremes, and values around the middle and ends of the range.
List<int> _samples(Format f) {
  final max = formatMaxValue[f]!;
  final min = _min(f);
  return {
    min,
    min + 1,
    min >> 1,
    -1,
    0,
    1,
    max ~/ 3,
    max >> 1,
    (max >> 1) + 1,
    max - 1,
    max,
  }.where((v) => v >= min && v <= max).toList()
    ..sort();
}

void main() {
  group('convertFormatValue', () {
    for (final from in _intFormats) {
      for (final to in [..._intFormats, ..._floatFormats]) {
        if (from == to) {
          continue;
        }
        test('${from.name} to ${to.name}', () {
          final isFloat = _floatFormats.contains(to);
          final toMax = isFloat ? 1 : formatMaxValue[to]!;
          final toMin = isFloat ? -1 : _min(to);

          expect(convertFormatValue(0, from, to), 0);
          expect(convertFormatValue(formatMaxValue[from]!, from, to), toMax);
          if (_isSigned(from)) {
            // Negative values clamp to 0 in unsigned formats.
            expect(convertFormatValue(_min(from), from, to),
                _isSigned(to) || isFloat ? toMin : 0);
          }

          num? previous;
          for (final v in _samples(from)) {
            final r = convertFormatValue(v, from, to);
            expect(r, inInclusiveRange(toMin, toMax), reason: '$v');
            if (previous != null) {
              expect(r, greaterThanOrEqualTo(previous), reason: '$v');
            }
            previous = r;
          }
        });
      }

      test('${from.name} round trips through float', () {
        for (final v in _samples(from)) {
          final f = convertFormatValue(v, from, Format.float32);
          expect(convertFormatValue(f, Format.float32, from), v, reason: '$v');
        }
      });
    }

    for (final to in _intFormats) {
      test('float to ${to.name}', () {
        expect(convertFormatValue(0.0, Format.float32, to), 0);
        expect(convertFormatValue(1.0, Format.float32, to), formatMaxValue[to]);
        expect(convertFormatValue(-1.0, Format.float32, to), _min(to));
      });
    }
  });
}
