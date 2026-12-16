import 'jpeg_adobe.dart';

/// Color mode of the components in a JPEG frame.
enum JpegColorMode {
  grayscale,
  grayscaleAlpha,
  rgb,
  yCbCr,
  rgba,
  cmyk,
  adobeCmyk,
  adobeYcck,
}

// Checks for the 'R', 'G', 'B' component identifiers.
bool _isRgbComponents(List<int> order) =>
    order.length == 3 &&
    order[0] == 0x52 &&
    order[1] == 0x47 &&
    order[2] == 0x42;

// Checks for the 'C', 'M', 'Y', 'K' component identifiers.
bool _isCmykComponents(List<int> order) =>
    order.length == 4 &&
    order[0] == 0x43 &&
    order[1] == 0x4d &&
    order[2] == 0x59 &&
    order[3] == 0x4b;

// Checks for the 0, 1, 2, 3 component identifiers.
bool _isRgbaComponents(List<int> order) =>
    order.length == 4 &&
    order[0] == 0 &&
    order[1] == 1 &&
    order[2] == 2 &&
    order[3] == 3;

/// Determines the color mode of a JPEG frame from its component identifiers
/// and optional Adobe marker.
JpegColorMode? getJpegColorMode(List<int>? componentsOrder, JpegAdobe? adobe) {
  if (componentsOrder == null) {
    return null;
  }
  switch (componentsOrder.length) {
    case 1:
      return JpegColorMode.grayscale;
    case 2:
      return JpegColorMode.grayscaleAlpha;
    case 3:
      if (adobe != null) {
        return adobe.transformCode == 1
            ? JpegColorMode.yCbCr
            : JpegColorMode.rgb;
      }
      return _isRgbComponents(componentsOrder)
          ? JpegColorMode.rgb
          : JpegColorMode.yCbCr;
    case 4:
      if (adobe != null) {
        return adobe.transformCode != 0
            ? JpegColorMode.adobeYcck
            : JpegColorMode.adobeCmyk;
      }
      if (_isCmykComponents(componentsOrder)) {
        return JpegColorMode.cmyk;
      }
      if (_isRgbaComponents(componentsOrder)) {
        return JpegColorMode.rgba;
      }
      return null;
    default:
      return null;
  }
}
