import 'dart:typed_data';

import '../image/image.dart';
import 'decode_info.dart';
import 'image_format.dart';

/// Reads an encoded image into memory. Pixel format, precision and channel
/// count depend on the source and decoder. Inspect [Image.format] and
/// [Image.numChannels] before using raw pixels.
///
/// Use [decode] for a complete image. For formats that support incremental
/// decoding, call [startDecode] once and then [decodeFrame] for individual
/// frames. TIFF frames represent pages and ICO frames can represent different
/// sizes.
abstract class Decoder {
  /// The maxPixels used by decoders created without one, including the
  /// decoders used by decodeImage. The default of 2^28 (16384 x 16384) allows
  /// very large images while preventing a small, malicious file from
  /// declaring dimensions that would exhaust memory. A full animation decode
  /// is limited to this many pixels across all of its frames.
  /// A value <= 0 disables the limit.
  static int defaultMaxPixels = 1 << 28;

  ImageFormat get format => ImageFormat.invalid;

  /// Checks whether [bytes] look like this format. A positive result can still
  /// be followed by a decode failure.
  bool isValidFile(Uint8List bytes);

  /// Decodes [bytes], including all animation frames by default. A zero-based
  /// [frame] requests a single stored frame, which may be only a partial
  /// update.
  ///
  /// Returns null if no image can be decoded. Invalid or oversized data can
  /// also throw an `ImageException`.
  Image? decode(Uint8List bytes, {int? frame});

  /// Reads the header and prepares [bytes] for [decodeFrame]. Returns format
  /// metadata or null on failure. Some formats require additional work during
  /// setup.
  DecodeInfo? startDecode(Uint8List bytes);

  /// How many frames are available to be decoded. [startDecode] should have
  /// been called first. Non animated image files will have a single frame.
  int numFrames();

  /// Reads zero-based [frame] after [startDecode]. For a still image request
  /// frame zero. An animation update can be smaller than the full canvas. Use
  /// the format metadata for placement and timing. Check for a null result
  /// before using the pixels.
  Image? decodeFrame(int frame);
}
