import 'dart:typed_data';

import '../image/image.dart';

/// Base class for image format encoders.
abstract class Encoder {
  /// Returns encoded bytes for [image]. When [singleFrame] is true only the
  /// supplied frame is requested. Otherwise multi-image encoders can include
  /// the other frames. Supported bit depths and metadata depend on the format.
  /// Empty images can throw an `ImageException`.
  Uint8List encode(Image image, {bool singleFrame = false});

  /// True if the encoder supports animated Images; otherwise false.
  bool get supportsAnimation => false;
}
