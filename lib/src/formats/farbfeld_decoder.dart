import 'dart:typed_data';

import '../color/color.dart';
import '../color/format.dart';
import '../image/image.dart';
import '../image/image_data_uint16.dart';
import '../util/image_exception.dart';
import '_guard_decode.dart';
import '_max_pixels.dart';
import 'decode_info.dart';
import 'decoder.dart';
import 'image_format.dart';

class FarbfeldInfo extends DecodeInfo {
  /// The width of the image canvas.
  @override
  int width = 0;

  /// The height of the image canvas.
  @override
  int height = 0;

  /// The suggested background color of the canvas.
  @override
  Color? get backgroundColor => null;

  /// The number of frames that can be decoded.
  @override
  int get numFrames => 1;
}

/// Decode a farbfeld image, which is always 16-bit RGBA.
///
/// See <https://tools.suckless.org/farbfeld/>.
class FarbfeldDecoder extends Decoder {
  static const _magic = [0x66, 0x61, 0x72, 0x62, 0x66, 0x65, 0x6c, 0x64];
  static const _headerSize = 16;

  FarbfeldInfo? info;
  Uint8List? _bytes;

  /// The maximum number of pixels (width * height) of the image. Larger
  /// images throw an [ImageException]. A value <= 0 disables the limit.
  final int maxPixels;

  FarbfeldDecoder({int? maxPixels})
      : maxPixels = maxPixels ?? Decoder.defaultMaxPixels;

  @override
  ImageFormat get format => ImageFormat.farbfeld;

  /// Is the given file a valid farbfeld image?
  @override
  bool isValidFile(Uint8List bytes) {
    if (bytes.length < _headerSize) {
      return false;
    }
    for (var i = 0; i < _magic.length; ++i) {
      if (bytes[i] != _magic[i]) {
        return false;
      }
    }
    return true;
  }

  @override
  DecodeInfo? startDecode(Uint8List bytes) =>
      guardDecode(() => _startDecode(bytes));

  DecodeInfo? _startDecode(Uint8List bytes) {
    info = null;
    _bytes = null;
    if (!isValidFile(bytes)) {
      return null;
    }

    final header = ByteData.sublistView(bytes, 0, _headerSize);
    final width = header.getUint32(8);
    final height = header.getUint32(12);
    checkPixels(width, height, maxPixels);

    _bytes = bytes;
    return info = FarbfeldInfo()
      ..width = width
      ..height = height;
  }

  @override
  int numFrames() => info != null ? 1 : 0;

  @override
  Image? decodeFrame(int frame) => guardDecode(_decodeFrame);

  Image? _decodeFrame() {
    final info = this.info;
    final bytes = _bytes;
    if (info == null || bytes == null) {
      return null;
    }

    // Check the size of the data before allocating the image. Dividing avoids
    // overflowing the size of a huge image.
    if ((bytes.length - _headerSize) ~/ 8 ~/ info.width < info.height) {
      throw ImageException('Truncated farbfeld image');
    }

    final image = Image(
        width: info.width,
        height: info.height,
        format: Format.uint16,
        numChannels: 4);

    // The samples are big-endian.
    final samples = (image.data! as ImageDataUint16).data;
    final data = ByteData.sublistView(bytes, _headerSize);
    for (var i = 0, n = samples.length; i < n; ++i) {
      samples[i] = data.getUint16(i * 2);
    }
    return image;
  }

  @override
  Image? decode(Uint8List bytes, {int? frame}) {
    if (startDecode(bytes) == null) {
      return null;
    }
    return decodeFrame(frame ?? 0);
  }
}
