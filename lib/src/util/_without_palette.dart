import '../image/image.dart';
import '_internal.dart';

/// [src] with each palette frame converted to the channels of its own
/// palette: convert(numChannels: src.numChannels) gives every frame the
/// channels of the first, so GIF frames with a 4 channel palette lost alpha.
/// The result has the format of the palette, because the format of the image is
/// that of its indices, and a 1 bit image can have a palette of 8 bit colors.
@internal
Image withoutPalette(Image src) {
  Image? first;
  for (final frame in src.frames) {
    final converted = frame.hasPalette
        ? frame.convert(
            format: frame.palette!.format,
            numChannels: frame.numChannels,
            noAnimation: true)
        : Image.from(frame, noAnimation: true);
    first?.addFrame(converted);
    first ??= converted;
  }

  return first!;
}

/// [src] converted by [withoutPalette] if any of its frames has a palette,
/// otherwise [src] itself.
@internal
Image withoutPalettes(Image src) =>
    src.frames.any((frame) => frame.hasPalette) ? withoutPalette(src) : src;

/// [src] with its palette frames converted when the first frame has no
/// palette. Transforms write blended colors into a copy of each frame, and
/// the copy of a later palette frame stored those colors as palette indices.
@internal
Image withoutLaterPalettes(Image src) =>
    src.hasPalette ? src : withoutPalettes(src);
