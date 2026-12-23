import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  final black = ColorRgb8(0, 0, 0);
  final white = ColorRgb8(255, 255, 255);
  final red = ColorRgb8(255, 0, 0);

  List<num> row(Image image, [int y = 0]) =>
      [for (var x = 0; x < image.width; ++x) image.getPixel(x, y).r];

  group('fillLinearGradient', () {
    test('horizontal, with the ends clamped', () {
      final image = Image(width: 7, height: 2);
      final result = fillLinearGradient(image,
          x1: 1, y1: 0, x2: 5, y2: 0, colors: [black, white]);
      expect(result, same(image));
      expect(row(image), [0, 0, 64, 128, 191, 255, 255]);
      expect(row(image, 1), row(image));
    });

    test('diagonal', () {
      final image = Image(width: 3, height: 3);
      fillLinearGradient(image,
          x1: 0, y1: 0, x2: 2, y2: 2, colors: [black, white]);
      expect(row(image), [0, 64, 128]);
      expect(row(image, 1), [64, 128, 191]);
      expect(row(image, 2), [128, 191, 255]);
    });

    test('stops', () {
      final image = Image(width: 5, height: 1);
      fillLinearGradient(image,
          x1: 0,
          y1: 0,
          x2: 4,
          y2: 0,
          colors: [black, white, black],
          stops: [0, 0.25, 0.75]);
      expect(row(image), [0, 255, 128, 0, 0]);

      // Equal stops are a hard edge.
      fillLinearGradient(image,
          x1: 0,
          y1: 0,
          x2: 4,
          y2: 0,
          colors: [black, black, white, white],
          stops: [0, 0.5, 0.5, 1]);
      expect(row(image), [0, 0, 255, 255, 255]);
    });

    test('colors are scaled to the image format', () {
      final u16 = Image(width: 2, height: 1, format: Format.uint16);
      fillLinearGradient(u16,
          x1: 0, y1: 0, x2: 1, y2: 0, colors: [black, white]);
      expect(row(u16), [0, 65535]);

      final f32 = Image(width: 3, height: 1, format: Format.float32);
      fillLinearGradient(f32,
          x1: 0, y1: 0, x2: 2, y2: 0, colors: [black, white]);
      expect(row(f32), [0, 0.5, 1]);
    });

    test('alpha', () {
      for (final nc in [2, 4]) {
        final image = Image(width: 3, height: 1, numChannels: nc);
        fillLinearGradient(image,
            x1: 0,
            y1: 0,
            x2: 2,
            y2: 0,
            colors: [ColorRgba8(255, 255, 255, 0), white]);
        expect([for (final p in image) p.a], [0, 128, 255]);
        expect(row(image), [255, 255, 255]);
      }
    });

    test('mask', () {
      final image = Image(width: 3, height: 1);
      final mask = Image(width: 3, height: 1)
        ..setPixelRgb(1, 0, 128, 128, 128)
        ..setPixelRgb(2, 0, 255, 255, 255);
      fillLinearGradient(image,
          x1: 0, y1: 0, x2: 2, y2: 0, colors: [red], mask: mask);
      expect(row(image), [0, 128, 255]);
    });

    test('without a length uses the last color', () {
      final image = Image(width: 2, height: 1);
      fillLinearGradient(image,
          x1: 1, y1: 0, x2: 1, y2: 0, colors: [black, white]);
      expect(row(image), [255, 255]);
    });

    test('invalid arguments', () {
      void fill(List<Color> colors, List<num>? stops) =>
          fillLinearGradient(Image(width: 2, height: 1),
              x1: 0, y1: 0, x2: 1, y2: 0, colors: colors, stops: stops);
      expect(() => fill([], null), throwsArgumentError);
      expect(() => fill([black, white], [0]), throwsArgumentError);
      expect(() => fill([black, white], [1, 0]), throwsArgumentError);
      expect(
          () => fillLinearGradient(
              Image(width: 2, height: 1, withPalette: true),
              x1: 0,
              y1: 0,
              x2: 1,
              y2: 0,
              colors: [black]),
          throwsA(isA<ImageException>()));
    });
  });

  group('fillRadialGradient', () {
    test('from the center to the radius', () {
      final image = Image(width: 7, height: 7);
      fillRadialGradient(image, x: 3, y: 3, radius: 2, colors: [white, black]);
      expect(row(image, 3), [0, 0, 128, 255, 128, 0, 0]);
      expect(
          [for (var y = 0; y < 7; ++y) image.getPixel(3, y).r], row(image, 3));
      expect(image.getPixel(0, 0).r, 0);
    });

    test('as a mask', () {
      final image = Image(width: 5, height: 1);
      final mask = Image(width: 5, height: 1);
      fillRadialGradient(mask, x: 2, y: 0, radius: 2, colors: [white, black]);
      fill(image, color: red, mask: mask);
      expect(row(image), [0, 128, 255, 128, 0]);
    });
  });

  test('gradient commands', () async {
    final cmd = Command()
      ..createImage(width: 3, height: 1)
      ..fillLinearGradient(x1: 0, y1: 0, x2: 2, y2: 0, colors: [black, white]);
    expect(row((await cmd.getImage())!), [0, 128, 255]);

    final cmd2 = Command()
      ..createImage(width: 3, height: 1)
      ..fillRadialGradient(x: 1, y: 0, radius: 1, colors: [white, black]);
    expect(row((await cmd2.getImage())!), [0, 255, 0]);
  });
}
