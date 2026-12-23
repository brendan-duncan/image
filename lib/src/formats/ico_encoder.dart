import 'dart:typed_data';

import '../image/image.dart';
import '../util/image_exception.dart';
import '../util/output_buffer.dart';
import '_check_encode.dart';
import 'encoder.dart';
import 'png_encoder.dart';

abstract class WinEncoder extends Encoder {
  int get type;

  /// Returns the color plane count for an icon or the horizontal hot spot in
  /// pixels for cursor entry [index].
  int colorPlanesOrXHotSpot(int index);

  /// Returns the bit depth for an icon or the vertical hot spot in pixels for
  /// cursor entry [index].
  int bitsPerPixelOrYHotSpot(int index);

  @override
  Uint8List encode(Image image, {bool singleFrame = false}) {
    checkEncode(image);
    if (image.hasAnimation && !singleFrame) {
      return encodeImages(image.frames);
    } else {
      return encodeImages([image]);
    }
  }

  @override
  bool get supportsAnimation => true;

  /// Encodes [images] in order as PNG-compressed icon or cursor entries. Each
  /// entry can have its own size. Width or height over 256 pixels throws
  /// [ImageException].
  Uint8List encodeImages(List<Image> images) {
    final count = images.length;

    final out = OutputBuffer()

      // header
      ..writeUint16(0) // reserved
      ..writeUint16(type) // type: ICO => 1; CUR => 2
      ..writeUint16(count);

    var offset = 6 + count * 16; // file header with image directory byte size

    final imageDataList = [<int>[]];

    var i = 0;
    for (var img in images) {
      if (img.width > 256 || img.height > 256) {
        throw ImageException('ICO and CUR support only sizes until 256');
      }

      out
        ..writeByte(img.width) // image width in pixels
        ..writeByte(img.height) // image height in pixels
        // Color count, should be 0 if more than 256 colors
        ..writeByte(0)
        ..writeByte(0) // Reserved
        ..writeUint16(colorPlanesOrXHotSpot(i))
        ..writeUint16(bitsPerPixelOrYHotSpot(i));

      // Use png instead of bmp encoded data, it's supported since Windows Vista
      final data = PngEncoder().encode(img, singleFrame: true);

      out
        ..writeUint32(data.length) // size of the image's data in bytes
        ..writeUint32(offset); // offset of data from the beginning of the file

      // add the size of bytes to get the new begin of the next image
      offset += data.length;
      i++;
      imageDataList.add(data);
    }

    for (var imageData in imageDataList) {
      out.writeBytes(imageData);
    }

    return out.getBytes();
  }
}

class IcoEncoder extends WinEncoder {
  @override
  int colorPlanesOrXHotSpot(int index) => 0;

  @override
  int bitsPerPixelOrYHotSpot(int index) => 32;

  @override
  int get type => 1;
}
