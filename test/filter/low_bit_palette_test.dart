import 'package:image/image.dart';
import 'package:test/test.dart';

void main() {
  // 1, 2 and 4 bit palette images have 8 bit colors, only their indices have
  // fewer bits.
  Image paletteImage(Format format, int numColors, int numChannels) {
    final image = Image(
        width: 12,
        height: 10,
        format: format,
        numChannels: numChannels,
        withPalette: true);
    for (var i = 0; i < numColors; ++i) {
      image.palette!.setRgba(
          i, 100 + i * 9, 150 - i * 7, (200 + i * 31) % 256, 255 - i * 10);
    }
    for (final p in image) {
      p.index = (p.x * 3 + p.y * 5) % numColors;
    }
    return image;
  }

  final functions = <String, Image Function(Image)>{
    'adjustColor': (i) => adjustColor(i, brightness: 1.1),
    'barrelDistortion': barrelDistortion,
    'billboard': billboard,
    'bleachBypass': bleachBypass,
    'bulgeDistortion': bulgeDistortion,
    'bumpToNormal': bumpToNormal,
    'chromaticAberration': chromaticAberration,
    'colorHalftone': colorHalftone,
    'colorOffset': (i) => colorOffset(i, red: 10),
    'contrast': (i) => contrast(i, contrast: 110),
    'convolution': (i) =>
        convolution(i, filter: [0, 1, 0, 1, 1, 1, 0, 1, 0], div: 5),
    'copyImageChannels': (i) =>
        copyImageChannels(i, from: i.clone(), red: Channel.green),
    'ditherImage': ditherImage,
    'ditherImageBayer': ditherImageBayer,
    'dotScreen': dotScreen,
    'edgeGlow': edgeGlow,
    'gamma': (i) => gamma(i, gamma: 1.1),
    'gaussianBlur': (i) => gaussianBlur(i, radius: 1),
    'grayscale': grayscale,
    'hexagonPixelate': hexagonPixelate,
    'histogramEqualization': histogramEqualization,
    'histogramEqualization color': (i) =>
        histogramEqualization(i, mode: HistogramEqualizeMode.color),
    'histogramStretch': histogramStretch,
    'invert': invert,
    'luminanceThreshold': luminanceThreshold,
    'monochrome': monochrome,
    'normalize': (i) => normalize(i, min: 20, max: 220),
    'pixelate': (i) => pixelate(i, size: 3),
    'quantize': quantize,
    'remapColors': (i) => remapColors(i, red: Channel.blue),
    'scaleRgba': (i) => scaleRgba(i, scale: ColorRgba8(200, 200, 200, 255)),
    'sepia': sepia,
    'sketch': sketch,
    'smooth': (i) => smooth(i, weight: 2),
    'sobel': sobel,
    'solarize': (i) => solarize(i, threshold: 100),
    'stretchDistortion': stretchDistortion,
    'vignette': vignette,
    'compositeImage': (i) => compositeImage(
        i,
        Image(width: 6, height: 6, numChannels: 4)
          ..clear(ColorRgba8(10, 90, 60, 128))),
    'copyCrop': (i) => copyCrop(i, x: 1, y: 1, width: 9, height: 8, radius: 3),
    'copyCropCircle': copyCropCircle,
    'copyCropSquircle': copyCropSquircle,
    'copyExpandCanvas': (i) => copyExpandCanvas(i, padding: 2),
    'copyRectify': (i) => copyRectify(i,
        topLeft: Point(1, 1),
        topRight: Point(10),
        bottomLeft: Point(0, 9),
        bottomRight: Point(11, 8),
        interpolation: Interpolation.linear),
    'copyResize': (i) =>
        copyResize(i, width: 7, interpolation: Interpolation.average),
    'copyResizeCropSquare': (i) => copyResizeCropSquare(i, size: 8, radius: 3),
    'copyRotate': (i) =>
        copyRotate(i, angle: 30, interpolation: Interpolation.linear),
  };

  test('getChannel reads the palette of low bit depth images', () {
    for (final format in [Format.uint1, Format.uint2, Format.uint4]) {
      final p = paletteImage(format, 2, 4).getPixel(1, 0);
      expect([
        for (final channel in [
          Channel.red,
          Channel.green,
          Channel.blue,
          Channel.alpha
        ])
          p.getChannel(channel)
      ], [
        p.r,
        p.g,
        p.b,
        p.a
      ], reason: '$format');
    }
  });

  for (final MapEntry(key: name, value: function) in functions.entries) {
    test('$name keeps the colors of low bit depth palette images', () {
      for (final (format, numColors) in [
        (Format.uint1, 2),
        (Format.uint2, 4),
        (Format.uint4, 16),
      ]) {
        for (final numChannels in [3, 4]) {
          final actual = function(paletteImage(format, numColors, numChannels));
          final expected =
              function(paletteImage(Format.uint8, numColors, numChannels));

          final reason = '$format, $numChannels channels';
          expect(actual.width, expected.width, reason: reason);
          expect(actual.height, expected.height, reason: reason);
          for (final p in actual) {
            final e = expected.getPixel(p.x, p.y);
            expect([p.r, p.g, p.b, p.a], [e.r, e.g, e.b, e.a],
                reason: '$reason, ${p.x},${p.y}');
          }
        }
      }
    });
  }
}
