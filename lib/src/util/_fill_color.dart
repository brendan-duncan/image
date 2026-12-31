import '../color/color.dart';
import '../image/image.dart';
import '_internal.dart';

/// Returns [color] in the format of [image], with an opaque alpha if it has 3
/// channels, as `Image.clear` does. On a palette image the color is returned
/// as it is, since writing it to a pixel looks up its index.
@internal
Color fillColor(Image image, Color color) => image.hasPalette
    ? color
    : color.convert(
        format: image.format,
        numChannels: color.length == 3 ? 4 : null,
        alpha: image.maxChannelValue);
