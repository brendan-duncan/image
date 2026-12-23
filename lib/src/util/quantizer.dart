import '../color/color.dart';
import '../image/image.dart';
import '../image/palette.dart';

enum QuantizerType { octree, neural, binary }

/// Abstract class for color quantizers, which reduce the total number of colors
/// used by an image to a given maximum, used to convert images to palette
/// images.
abstract class Quantizer {
  Palette get palette;

  /// Find the index of the closest color to [c] in the colorMap.
  Color getQuantizedColor(Color c);

  /// Returns the palette index chosen for [c] by this quantizer.
  int getColorIndex(Color c);

  /// Returns the palette index chosen for the 8-bit [r], [g] and [b] samples.
  int getColorIndexRgb(int r, int g, int b);

  /// Convert the [image] to a palette image.
  Image getIndexImage(Image image) {
    final target = Image(
        width: image.width,
        height: image.height,
        numChannels: 1,
        palette: palette);

    final ti = target.iterator..moveNext();
    target
      ..frameIndex = image.frameIndex
      ..frameType = image.frameType
      ..frameDuration = image.frameDuration;

    for (final p in image) {
      final t = ti.current;
      t[0] = getColorIndex(p);
      ti.moveNext();
    }

    return target;
  }
}
