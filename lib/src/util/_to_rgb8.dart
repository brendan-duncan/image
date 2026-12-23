import '../color/format.dart';
import '../image/image.dart';

/// The quantizers and ditherers read 8-bit red, green and blue values, so
/// converts any other format, and grayscale images, to that.
Image toRgb8(Image image) {
  if (image.format == Format.uint8 && image.numChannels >= 3) {
    return image;
  }
  return image.convert(
      format: Format.uint8,
      numChannels: image.numChannels == 4 ? 4 : 3,
      noAnimation: true)
    ..frameIndex = image.frameIndex;
}
