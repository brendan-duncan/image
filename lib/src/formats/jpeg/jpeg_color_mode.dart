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

// The number of components of each color mode.
int _numComponents(JpegColorMode mode) {
  switch (mode) {
    case JpegColorMode.grayscale:
      return 1;
    case JpegColorMode.grayscaleAlpha:
      return 2;
    case JpegColorMode.rgb:
    case JpegColorMode.yCbCr:
      return 3;
    case JpegColorMode.rgba:
    case JpegColorMode.cmyk:
    case JpegColorMode.adobeCmyk:
    case JpegColorMode.adobeYcck:
      return 4;
  }
}

/// Determines the color mode of a JPEG frame from its component identifiers
/// and optional Adobe marker.
///
/// A container such as TIFF can give the color space of the samples as
/// [declared], as libtiff does, which is then used instead of guessing from
/// the component identifiers. Declared [JpegColorMode.rgb] samples are still
/// converted from YCbCr if the stream says they are, with a JFIF marker
/// ([jfif]) or an Adobe transform of 1, and declared [JpegColorMode.cmyk]
/// samples with an Adobe transform of 2 are YCCK. A [declared] mode with a
/// different number of components than the frame is ignored.
///
/// Without a declared mode, a 4 component frame with no Adobe marker is only
/// supported with the 'C', 'M', 'Y', 'K' component identifiers.
JpegColorMode? getJpegColorMode(List<int>? componentsOrder, JpegAdobe? adobe,
    {JpegColorMode? declared, bool jfif = false}) {
  if (componentsOrder == null) {
    return null;
  }
  if (declared != null && _numComponents(declared) == componentsOrder.length) {
    switch (declared) {
      case JpegColorMode.rgb:
        return jfif || adobe?.transformCode == 1
            ? JpegColorMode.yCbCr
            : JpegColorMode.rgb;
      case JpegColorMode.cmyk:
        return adobe != null && adobe.transformCode == 2
            ? JpegColorMode.adobeYcck
            : JpegColorMode.cmyk;
      default:
        return declared;
    }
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
      return null;
    default:
      return null;
  }
}
