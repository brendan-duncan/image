import 'dart:typed_data';

import '../color/format.dart';
import '../image/image.dart';
import '../image/image_data_uint16.dart';
import '_check_encode.dart';
import 'encoder.dart';

/// Encode a farbfeld image, which is always 16-bit RGBA. Images in other
/// formats are converted.
///
/// See <https://tools.suckless.org/farbfeld/>.
class FarbfeldEncoder extends Encoder {
  @override
  Uint8List encode(Image image, {bool singleFrame = false}) {
    checkEncode(image);
    if (image.format != Format.uint16 ||
        image.numChannels != 4 ||
        image.hasPalette) {
      image = image.convert(
          format: Format.uint16, numChannels: 4, noAnimation: true);
    }

    final samples = (image.data! as ImageDataUint16).data;
    final n = image.width * image.height * 4;
    final bytes = Uint8List(16 + n * 2)..setAll(0, 'farbfeld'.codeUnits);
    // The header and samples are big-endian.
    final out = ByteData.sublistView(bytes)
      ..setUint32(8, image.width)
      ..setUint32(12, image.height);
    for (var i = 0, o = 16; i < n; ++i, o += 2) {
      out.setUint16(o, samples[i]);
    }
    return bytes;
  }
}
