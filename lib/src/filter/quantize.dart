import '../color/format.dart';
import '../image/image.dart';
import '../util/binary_quantizer.dart';
import '../util/neural_quantizer.dart';
import '../util/octree_quantizer.dart';
import '../util/quantizer.dart';
import 'dither_image.dart';

enum QuantizeMethod { neuralNet, octree, binary }

/// Quantize the number of colors in image to 256.
Image quantize(
  Image src, {
  int numberOfColors = 256,
  QuantizeMethod method = QuantizeMethod.neuralNet,
  DitherKernel dither = DitherKernel.none,
  // Use ditherScanOrder: DitherScanOrder.serpentine instead.
  bool ditherSerpentine = false,
  DitherScanOrder? ditherScanOrder,
  double ditherStrength = 1.0,
}) {
  // The quantizers and ditherer read 8-bit red, green and blue values, so
  // expand grayscale images, with or without a palette.
  if (src.numChannels < 3) {
    src = src.convert(format: Format.uint8, numChannels: 3, noAnimation: true)
      ..frameIndex = src.frameIndex;
  }

  Quantizer quantizer;

  if (method == QuantizeMethod.octree || numberOfColors < 4) {
    quantizer = OctreeQuantizer(src, numberOfColors: numberOfColors);
  } else if (method == QuantizeMethod.neuralNet) {
    quantizer = NeuralQuantizer(src, numberOfColors: numberOfColors);
  } else {
    quantizer = BinaryQuantizer();
  }

  final order = ditherScanOrder ??
      (ditherSerpentine ? DitherScanOrder.serpentine : DitherScanOrder.raster);

  return ditherImage(
    src,
    quantizer: quantizer,
    kernel: dither,
    scanOrder: order,
    strength: ditherStrength,
  );
}
