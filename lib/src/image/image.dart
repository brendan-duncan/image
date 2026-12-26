import 'dart:math';
import 'dart:typed_data';

import '../color/channel_order.dart';
import '../color/color.dart';
import '../color/color_uint8.dart';
import '../color/format.dart';
import '../exif/exif_data.dart';
import '../util/_alpha_weight.dart';
import '../util/_internal.dart';
import '../util/color_util.dart';
import '../util/image_exception.dart';
import '_palette_index.dart';
import 'icc_profile.dart';
import 'image_data.dart';
import 'image_data_float16.dart';
import 'image_data_float32.dart';
import 'image_data_float64.dart';
import 'image_data_int16.dart';
import 'image_data_int32.dart';
import 'image_data_int8.dart';
import 'image_data_uint1.dart';
import 'image_data_uint16.dart';
import 'image_data_uint2.dart';
import 'image_data_uint32.dart';
import 'image_data_uint4.dart';
import 'image_data_uint8.dart';
import 'interpolation.dart';
import 'palette.dart';
import 'palette_float16.dart';
import 'palette_float32.dart';
import 'palette_float64.dart';
import 'palette_int16.dart';
import 'palette_int32.dart';
import 'palette_int8.dart';
import 'palette_uint16.dart';
import 'palette_uint32.dart';
import 'palette_uint8.dart';
import 'pixel.dart';

/// The type of image this frame represents. Multi-page formats, such as
/// Tiff, can represent the frames of an animation as pages in a document.
enum FrameType {
  /// The frames of this document are to be interpreted as animation.
  animation,

  /// The frames of this document are to be interpreted as pages of a document.
  page,

  /// The frames of this document are to be interpreted as a sequence of images.
  sequence
}

/// An Image is a container for [ImageData] and other various meta-data
/// representing an image in memory.
class Image extends Iterable<Pixel> {
  ImageData? data;

  /// Named non-color channels used by this image.
  Map<String, ImageData>? extraChannels;
  IccProfile? iccProfile;
  Map<String, String>? textData;
  ExifData? _exif;

  /// The suggested background color to clear the canvas with.
  Color? backgroundColor;

  /// How many times should the animation loop (0 means forever)?
  int loopCount;

  /// How should the frames be interpreted?  If [FrameType.animation], the
  /// frames are part of an animated sequence. If [FrameType.page], the frames
  /// are the pages of a document.
  FrameType frameType;

  /// The list of sub-frames for the image, if it's an animation. An image
  /// is considered animated if it has more than one frame, as the first
  /// frame will be the image itself.
  late List<Image> frames = [];

  /// How long this frame should be displayed, in milliseconds.
  /// A duration of 0 indicates no delay and the next frame will be drawn
  /// as quickly as it can.
  int frameDuration;

  /// Index of this image in the parent animations frame list.
  int frameIndex;

  /// Creates an image with the given dimensions and format.
  Image(
      {required int width,
      required int height,
      Format format = Format.uint8,
      int numChannels = 3,
      bool withPalette = false,
      Format paletteFormat = Format.uint8,
      Palette? palette,
      ExifData? exif,
      IccProfile? iccp,
      this.textData,
      this.loopCount = 0,
      this.frameType = FrameType.sequence,
      this.backgroundColor,
      this.frameDuration = 0,
      this.frameIndex = 0}) {
    frames.add(this);
    _initialize(width, height,
        format: format,
        numChannels: numChannels,
        withPalette: withPalette,
        paletteFormat: paletteFormat,
        palette: palette,
        exif: exif,
        iccp: iccp);
  }

  Image.fromResized(Image other,
      {required int width, required int height, bool noAnimation = false})
      : _exif = other._exif?.clone(),
        iccProfile = other.iccProfile?.clone(),
        frameType = other.frameType,
        loopCount = other.loopCount,
        backgroundColor = other.backgroundColor?.clone(),
        frameDuration = other.frameDuration,
        frameIndex = other.frameIndex {
    _createImageData(
        width, height, other.format, other.numChannels, other.palette);

    if (other.extraChannels != null) {
      extraChannels = Map<String, ImageData>.from(other.extraChannels!);
    }
    if (other.textData != null) {
      textData = Map<String, String>.from(other.textData!);
    }
    frames.add(this);

    if (!noAnimation) {
      final numFrames = other.numFrames;
      for (var fi = 1; fi < numFrames; ++fi) {
        final frame = other.frames[fi];
        addFrame(Image.fromResized(frame, width: width, height: height));
      }
    }
  }

  /// Creates a copy of the given Image [other].
  Image.from(Image other, {bool noAnimation = false, bool noPixels = false})
      : data = other.data?.clone(noPixels: noPixels),
        _exif = other._exif?.clone(),
        iccProfile = other.iccProfile?.clone(),
        frameType = other.frameType,
        loopCount = other.loopCount,
        backgroundColor = other.backgroundColor?.clone(),
        frameDuration = other.frameDuration,
        frameIndex = other.frameIndex {
    if (other.extraChannels != null) {
      extraChannels = Map<String, ImageData>.from(other.extraChannels!);
    }
    if (other.textData != null) {
      textData = Map<String, String>.from(other.textData!);
    }
    frames.add(this);
    if (!noAnimation && other.hasAnimation) {
      final numFrames = other.numFrames;
      for (var fi = 1; fi < numFrames; ++fi) {
        final frame = other.frames[fi];
        addFrame(Image.from(frame));
      }
    }
  }

  /// Creates a frame that has a copy of the pixels of [other], without its
  /// other frames. The metadata is shared and not copied, as it can be large
  /// and an animation can have many small frames.
  @internal
  Image.frameFrom(Image other)
      : data = other.data?.clone(),
        _exif = other._exif,
        iccProfile = other.iccProfile,
        textData = other.textData,
        frameType = other.frameType,
        loopCount = other.loopCount,
        backgroundColor = other.backgroundColor?.clone(),
        frameDuration = other.frameDuration,
        frameIndex = other.frameIndex {
    frames.add(this);
  }

  /// Creates an empty image.
  Image.empty()
      : loopCount = 0,
        frameType = FrameType.sequence,
        frameDuration = 0,
        frameIndex = 0;

  /// Create an image from raw data in [bytes].
  ///
  /// [format] defines the data type of pixel channel values. [Format.uint8]
  /// is the most typical format for images, where each pixel value is an
  /// unsigned byte with values from 0 to 255.
  ///
  /// [rowStride] is the row stride, in bytes, of the source data [bytes].
  /// This may be different than the rowStride of the [Image], as some data
  /// sources align rows to different byte alignments and include padding.
  /// [bytesOffset] can be specified to start reading the [bytes] data starting
  /// from that value.
  ///
  /// [numChannels] specifies the number of channels per pixel in [bytes].
  /// If omitted, the count is inferred from [order]. If both are omitted,
  /// the count defaults to 3.
  ///
  /// [order] describes the source layout. For example, [ChannelOrder.bgra]
  /// rearranges BGRA into RGBA. For a typed list view pass its byte offset as
  /// well as its buffer. Use a decoder for encoded JPEG or PNG bytes.
  ///
  /// ```dart
  /// final rgba = image
  ///     .convert(format: img.Format.uint8, numChannels: 4)
  ///     .toUint8List();
  /// final copy = img.Image.fromBytes(
  ///     width: image.width, height: image.height, bytes: rgba.buffer,
  ///     bytesOffset: rgba.offsetInBytes, numChannels: 4);
  /// ```
  Image.fromBytes(
      {required int width,
      required int height,
      required ByteBuffer bytes,
      int bytesOffset = 0,
      Format format = Format.uint8,
      int? numChannels,
      int? rowStride,
      bool withPalette = false,
      Format paletteFormat = Format.uint8,
      Palette? palette,
      ExifData? exif,
      IccProfile? iccp,
      ChannelOrder? order,
      this.textData,
      this.loopCount = 0,
      this.frameType = FrameType.sequence,
      this.backgroundColor,
      this.frameDuration = 0,
      this.frameIndex = 0}) {
    frames.add(this);

    numChannels ??= order != null ? channelOrderLength[order] : 3;

    if (numChannels! < 0 || numChannels > 4) {
      throw ImageException('An Image can only have 1-4 channels.');
    }

    order ??= numChannels == 3
        ? ChannelOrder.rgb
        : numChannels == 4
            ? ChannelOrder.rgba
            : numChannels == 1
                ? ChannelOrder.red
                : ChannelOrder.grayAlpha;

    if (numChannels == 1) {
      // There is only one channel order
      order = ChannelOrder.red;
    } else if (numChannels == 2) {
      // There is only one channel order
      order = ChannelOrder.grayAlpha;
    } else if (numChannels == 3) {
      if (order != ChannelOrder.rgb && order != ChannelOrder.bgr) {
        // The user asked for a channel order that conflicts with the number
        // of channels.
        order = ChannelOrder.rgb;
      }
    } else if (numChannels == 4) {
      if (order != ChannelOrder.bgra &&
          order != ChannelOrder.rgba &&
          order != ChannelOrder.abgr &&
          order != ChannelOrder.argb) {
        // The user asked for a channel order that conflicts with the number
        // of channels.
        order = ChannelOrder.rgba;
      }
    }

    _initialize(width, height,
        format: format,
        numChannels: numChannels,
        withPalette: withPalette,
        paletteFormat: paletteFormat,
        palette: palette,
        exif: exif,
        iccp: iccp);

    if (data == null) {
      return;
    }

    final toBytes = data!.toUint8List();
    final fromBytes = Uint8List.view(bytes, bytesOffset);

    rowStride ??= getRowStride(width, numChannels, format);
    final dataStride = data!.rowStride;
    final stride = min(rowStride, dataStride);

    var dOff = 0;
    var bOff = 0;
    for (int y = 0; y < height; ++y, bOff += rowStride, dOff += dataStride) {
      final bRow = Uint8List.sublistView(fromBytes, bOff, bOff + stride);
      toBytes.setRange(dOff, dOff + stride, bRow);
    }

    if (numChannels == 3 && order == ChannelOrder.bgr) {
      for (final p in this) {
        final r = p.r;
        p
          ..r = p.b
          ..b = r;
      }
    } else if (numChannels == 4 && order == ChannelOrder.abgr) {
      for (final p in this) {
        final r = p.r;
        final g = p.g;
        final b = p.b;
        final a = p.a;
        p
          ..r = a
          ..g = b
          ..b = g
          ..a = r;
      }
    } else if (numChannels == 4 && order == ChannelOrder.argb) {
      for (final p in this) {
        final r = p.r;
        final g = p.g;
        final b = p.b;
        final a = p.a;
        p
          ..r = a
          ..g = r
          ..b = g
          ..a = b;
      }
    } else if (numChannels == 4 && order == ChannelOrder.bgra) {
      for (final p in this) {
        final r = p.r;
        final g = p.g;
        final b = p.b;
        final a = p.a;
        p
          ..r = b
          ..g = g
          ..b = r
          ..a = a;
      }
    }
  }

  /// An image is considered animated if it has more than one frame, as the
  /// first image in the frames list is the image itself.
  bool get hasAnimation => frames.length > 1;

  /// The number of frames in this Image. An Image will have at least one
  /// frame, itself, so it's considered animated if it has more than one
  /// frame.
  int get numFrames => frames.length;

  /// Returns the frame at zero-based [index]. Frame zero is this image. An
  /// index outside the frame list throws [RangeError].
  Image getFrame(int index) => frames[index];

  /// Appends [image] by reference, sets its frame index and returns it. Omit
  /// [image] for a blank frame with the same dimensions and layout. Frame zero
  /// is the image itself. Use `singleFrame: true` when encoding it as a still
  /// PNG.
  Image addFrame([Image? image]) {
    image ??= Image.from(this, noAnimation: true, noPixels: true);
    image.frameIndex = frames.length;
    if (frames.isEmpty || frames.last != image) {
      frames.add(image);
    }
    return image;
  }

  void _initialize(int width, int height,
      {Format format = Format.uint8,
      int numChannels = 3,
      bool withPalette = false,
      Format paletteFormat = Format.uint8,
      Palette? palette,
      ExifData? exif,
      IccProfile? iccp}) {
    if (width < 0 || height < 0) {
      throw ArgumentError('Invalid image dimensions ${width}x$height');
    }
    iccProfile = iccp;
    if (exif != null) {
      _exif = ExifData.from(exif);
    }
    if (palette == null && withPalette && supportsPalette) {
      palette = _createPalette(format, paletteFormat, numChannels);
    }
    _createImageData(width, height, format, numChannels, palette);
  }

  void _createImageData(
      int width, int height, Format format, int numChannels, Palette? palette) {
    switch (format) {
      case Format.uint1:
        if (palette == null) {
          data = ImageDataUint1(width, height, numChannels);
        } else {
          data = ImageDataUint1.palette(width, height, palette);
        }
        break;
      case Format.uint2:
        if (palette == null) {
          data = ImageDataUint2(width, height, numChannels);
        } else {
          data = ImageDataUint2.palette(width, height, palette);
        }
        break;
      case Format.uint4:
        if (palette == null) {
          data = ImageDataUint4(width, height, numChannels);
        } else {
          data = ImageDataUint4.palette(width, height, palette);
        }
        break;
      case Format.uint8:
        if (palette == null) {
          data = ImageDataUint8(width, height, numChannels);
        } else {
          data = ImageDataUint8.palette(width, height, palette);
        }
        break;
      case Format.uint16:
        if (palette == null) {
          data = ImageDataUint16(width, height, numChannels);
        } else {
          data = ImageDataUint16.palette(width, height, palette);
        }
        break;
      case Format.uint32:
        data = ImageDataUint32(width, height, numChannels);
        break;
      case Format.int8:
        data = ImageDataInt8(width, height, numChannels);
        break;
      case Format.int16:
        data = ImageDataInt16(width, height, numChannels);
        break;
      case Format.int32:
        data = ImageDataInt32(width, height, numChannels);
        break;
      case Format.float16:
        data = ImageDataFloat16(width, height, numChannels);
        break;
      case Format.float32:
        data = ImageDataFloat32(width, height, numChannels);
        break;
      case Format.float64:
        data = ImageDataFloat64(width, height, numChannels);
        break;
    }
  }

  /// Returns an independent copy. Set [noAnimation] to omit later frames.
  /// [noPixels] skips copying pixel values for the first frame. Use both flags
  /// to allocate a blank frame with the same layout.
  Image clone({bool noAnimation = false, bool noPixels = false}) =>
      Image.from(this, noAnimation: noAnimation, noPixels: noPixels);

  /// String representation of the image.
  @override
  String toString() => 'Image($width, $height, ${format.name}, $numChannels)';

  /// The width of the image in pixels.
  int get width => data?.width ?? 0;

  /// The height of the image in pixels.
  int get height => data?.height ?? 0;

  /// The format of the image pixels.
  Format get format => data?.format ?? Format.uint8;

  /// The general type of the format, whether it's Uint data, Int data, or
  /// Float data (regardless of precision).
  FormatType get formatType => data?.formatType ?? FormatType.uint;

  bool get hasExif => _exif != null;

  /// The exif metadata for the image. If an ExifData hasn't been created
  /// for the image yet, one will be added.
  ExifData get exif {
    _exif ??= ExifData();
    return _exif!;
  }

  set exif(ExifData exif) => _exif = exif;

  /// Whether the image contains an auxiliary channel with this [name], such as
  /// a depth map.
  bool hasExtraChannel(String name) =>
      extraChannels != null && extraChannels!.containsKey(name);

  /// Returns the stored auxiliary data for [name], or null if absent. Edits to
  /// the returned data affect this image.
  ImageData? getExtraChannel(String name) =>
      extraChannels != null ? extraChannels![name] : null;

  /// Stores [data] under [name] without copying it. Pass null to remove that
  /// extra channel. The main pixel layout stays unchanged.
  void setExtraChannel(String name, ImageData? data) {
    if (extraChannels == null && data == null) {
      return;
    }

    extraChannels ??= {};

    if (data == null) {
      extraChannels!.remove(name);
    } else {
      extraChannels![name] = data;
    }

    if (extraChannels!.isEmpty) {
      extraChannels = null;
    }
  }

  /// Returns a pixel iterator for iterating over all of the pixels in the
  /// image.
  @override
  Iterator<Pixel> get iterator => data!.iterator;

  /// Returns a pixel iterator for iterating over a rectangular range of pixels
  /// in the image.
  Iterator<Pixel> getRange(int x, int y, int width, int height) =>
      data!.getRange(x, y, width, height);

  /// Is true if the image is valid and has data.
  bool get isValid => data != null && width > 0 && height > 0;

  /// The [ByteBuffer] of the image storage data.
  ByteBuffer get buffer => data?.buffer ?? Uint8List(0).buffer;

  /// Get a Uint8List view of the image storage data.
  Uint8List toUint8List() => data?.toUint8List() ?? buffer.asUint8List();

  /// Similar to toUint8List, but will convert the channels of the image pixels
  /// to the given [order]. If that happens, the returned bytes will be a copy
  /// and not a direct view of the image data. If the number of channels needed
  /// by [order] differs from what the image has, the bytes will come from a
  /// converted image. If the converted image needs an alpha channel added,
  /// then you can use the [alpha] argument to specify the value of the
  /// added alpha channel.
  Uint8List getBytes({ChannelOrder? order, num? alpha}) {
    var self = this;
    if (order != null && channelOrderLength[order] != numChannels) {
      self = convert(numChannels: channelOrderLength[order], alpha: alpha);
    }
    return self.data?.getBytes(order: order, inPlace: self != this) ??
        toUint8List();
  }

  /// The length in bytes of the image data buffer.
  int get lengthInBytes => data?.buffer.lengthInBytes ?? 0;

  /// The length in bytes of a row of pixels in the image buffer.
  int get rowStride => data?.rowStride ?? 0;

  /// The number of color channels for the image.
  int get numChannels => palette?.numChannels ?? data?.numChannels ?? 0;

  /// Is true if the image format is a low dynamic range (regular) image.
  bool get isLdrFormat => data?.isLdrFormat ?? false;

  /// Is true if the image is a high dynamic range image.
  bool get isHdrFormat => data?.isHdrFormat ?? false;

  /// Is true if the image has a palette.
  bool get hasPalette => data?.palette != null;

  /// The palette if the image has one, null otherwise.
  Palette? get palette => data?.palette;

  set palette(Palette? p) {
    data?.palette = p;
  }

  /// The number of bits per color channel.
  int get bitsPerChannel => data?.bitsPerChannel ?? 0;

  /// True if the Image has an alpha channel.
  bool get hasAlpha => numChannels == 2 || numChannels == 4;

  /// Remap the color channels to the given [order]. Normally Image color
  /// channels are stored in rgba order for 4 channel images, and
  /// rgb order for 3 channel images. This method lets you re-arrange the
  /// color channels in-place without needing to clone the image for preparing
  /// image data for external usage that requires alternative channel ordering.
  void remapChannels(ChannelOrder order) {
    if (numChannels == 4) {
      if (order == ChannelOrder.abgr ||
          order == ChannelOrder.argb ||
          order == ChannelOrder.bgra) {
        if (order == ChannelOrder.abgr) {
          for (final p in this) {
            final r = p.r;
            final g = p.g;
            final b = p.b;
            final a = p.a;
            p
              ..r = a
              ..g = b
              ..b = g
              ..a = r;
          }
        } else if (order == ChannelOrder.argb) {
          for (final p in this) {
            final r = p.r;
            final g = p.g;
            final b = p.b;
            final a = p.a;
            p
              ..r = a
              ..g = r
              ..b = g
              ..a = b;
          }
        } else if (order == ChannelOrder.bgra) {
          for (final p in this) {
            final r = p.r;
            final g = p.g;
            final b = p.b;
            final a = p.a;
            p
              ..r = b
              ..g = g
              ..b = r
              ..a = a;
          }
        }
      }
    } else if (numChannels == 3) {
      if (order == ChannelOrder.bgr) {
        for (final p in this) {
          final r = p.r;
          p
            ..r = p.b
            ..b = r;
        }
      }
    }
  }

  /// Returns true if the given pixel coordinates is within the dimensions
  /// of the image.
  bool isBoundsSafe(num x, num y) =>
      x >= 0 && y >= 0 && x < width && y < height;

  /// Create a [Color] object with the format and number of channels of the
  /// image.
  Color getColor(num r, num g, num b, [num? a]) =>
      data?.getColor(r, g, b, a) ?? ColorUint8(0);

  /// Returns a writable view at ([x], [y]). Changes to its channels update
  /// this image. Pass a compatible [pixel] to reuse its storage in a loop.
  /// Coordinates must be in bounds. Use [getPixelSafe] or [getPixelClamped] if
  /// they might fall outside the image.
  Pixel getPixel(int x, int y, [Pixel? pixel]) =>
      data?.getPixel(x, y, pixel) ?? Pixel.undefined;

  /// Get the pixel from the given [x], [y] coordinate. If the pixel coordinates
  /// are out of bounds, PixelUndefined is returned.
  Pixel getPixelSafe(int x, int y, [Pixel? pixel]) {
    if (x < 0 || x >= width || y < 0 || y >= height) {
      return Pixel.undefined;
    }
    return getPixel(x, y, pixel);
  }

  /// Get the pixel from the given [x], [y] coordinate. If the pixel coordinates
  /// are out of range of the image, they will be clamped to the resolution.
  Pixel getPixelClamped(int x, int y, [Pixel? pixel]) {
    x = x.clamp(0, width - 1);
    y = y.clamp(0, height - 1);
    return getPixel(x, y, pixel);
  }

  /// Reads the raw palette index at ([x], [y]), or the first channel for
  /// direct color. Supply in-bounds coordinates. Use [getPixel] to access the
  /// corresponding color.
  int getPixelIndex(int x, int y) => data?.getPixel(x, y).index.toInt() ?? 0;

  /// Get the pixel using the given [interpolation] type for non-integer pixel
  /// coordinates.
  Color getPixelInterpolate(num fx, num fy,
      {Interpolation interpolation = Interpolation.linear}) {
    switch (interpolation) {
      case Interpolation.nearest:
        return getPixelSafe(fx.toInt(), fy.toInt());
      case Interpolation.linear:
      case Interpolation.average:
        return getPixelLinear(fx, fy);
      case Interpolation.cubic:
      case Interpolation.lanczos:
        return getPixelCubic(fx, fy);
    }
  }

  /// Get the pixel using linear interpolation for non-integer pixel
  /// coordinates.
  Color getPixelLinear(num fx, num fy) {
    final x = fx.toInt() - (fx >= 0 ? 0 : 1);
    final nx = x + 1;
    final y = fy.toInt() - (fy >= 0 ? 0 : 1);
    final ny = y + 1;
    final dx = fx - x;
    final dy = fy - y;

    num linear(num icc, num inc, num icn, num inn) =>
        icc +
        dx * (inc - icc + dy * (icc + inn - icn - inc)) +
        dy * (icn - icc);

    final icc = getPixelSafe(x, y);
    final icn = ny >= height ? icc : getPixelSafe(x, ny);
    final inc = nx >= width ? icc : getPixelSafe(nx, y);
    final inn = nx >= width || ny >= height ? icc : getPixelSafe(nx, ny);

    // Plain blend mixes RGB of transparent taps into visible ones, so taps
    // with different alpha are weighted by alpha
    final centerAlpha = icc.a;
    final rightAlpha = inc.a;
    final belowAlpha = icn.a;
    final diagonalAlpha = inn.a;
    final alpha = linear(centerAlpha, rightAlpha, belowAlpha, diagonalAlpha);
    // Image without alpha channel keeps plain blend, also with taps outside
    // image, which have alpha 0
    final isUniform = !hasAlpha ||
        (centerAlpha == rightAlpha &&
            centerAlpha == belowAlpha &&
            centerAlpha == diagonalAlpha);

    if (!isUniform && alpha > 0) {
      return _weightedLinearColor(icc, inc, icn, inn, dx, dy, alpha);
    }

    return getColor(
        linear(icc.r, inc.r, icn.r, inn.r),
        linear(icc.g, inc.g, icn.g, inn.g),
        linear(icc.b, inc.b, icn.b, inn.b),
        alpha);
  }

  /// Get the pixel using cubic interpolation for non-integer pixel
  /// coordinates.
  Color getPixelCubic(num fx, num fy) {
    final x = fx.toInt() - (fx >= 0.0 ? 0 : 1);
    final px = x - 1;
    final nx = x + 1;
    final ax = x + 2;
    final y = fy.toInt() - (fy >= 0.0 ? 0 : 1);
    final py = y - 1;
    final ny = y + 1;
    final ay = y + 2;

    final dx = fx - x;
    final dy = fy - y;

    num cubic(num dx, num ipp, num icp, num inp, num iap) =>
        icp +
        0.5 *
            (dx * (-ipp + inp) +
                dx * dx * (2 * ipp - 5 * icp + 4 * inp - iap) +
                dx * dx * dx * (-ipp + 3 * icp - 3 * inp + iap));

    final icc = getPixelSafe(x, y);
    final iccAlpha = icc.a;

    final ipp = px < 0 || py < 0 ? icc : getPixelSafe(px, py);
    final icp = py < 0 ? icc : getPixelSafe(x, py);
    final inp = py < 0 || nx >= width ? icc : getPixelSafe(nx, py);
    final iap = ax >= width || py < 0 ? icc : getPixelSafe(ax, py);

    // Reading alpha of 16 taps again to compare them cost 22% on uint16 RGBA,
    // so each row keeps alpha of its 4 taps in locals
    final ippAlpha = ipp.a;
    final icpAlpha = icp.a;
    final inpAlpha = inp.a;
    final iapAlpha = iap.a;
    final ip3 = cubic(dx, ippAlpha, icpAlpha, inpAlpha, iapAlpha);

    final isPreviousRowUniform = identical(ippAlpha, iccAlpha) &&
        identical(icpAlpha, iccAlpha) &&
        identical(inpAlpha, iccAlpha) &&
        identical(iapAlpha, iccAlpha);

    final ipc = px < 0 ? icc : getPixelSafe(px, y);
    final inc = nx >= width ? icc : getPixelSafe(nx, y);
    final iac = ax >= width ? icc : getPixelSafe(ax, y);

    final ipcAlpha = ipc.a;
    final incAlpha = inc.a;
    final iacAlpha = iac.a;
    final ic3 = cubic(dx, ipcAlpha, iccAlpha, incAlpha, iacAlpha);

    final isCurrentRowUniform = identical(ipcAlpha, iccAlpha) &&
        identical(incAlpha, iccAlpha) &&
        identical(iacAlpha, iccAlpha);

    final ipn = px < 0 || ny >= height ? icc : getPixelSafe(px, ny);
    final icn = ny >= height ? icc : getPixelSafe(x, ny);
    final inn = nx >= width || ny >= height ? icc : getPixelSafe(nx, ny);
    final ian = ax >= width || ny >= height ? icc : getPixelSafe(ax, ny);

    final ipnAlpha = ipn.a;
    final icnAlpha = icn.a;
    final innAlpha = inn.a;
    final ianAlpha = ian.a;
    final in3 = cubic(dx, ipnAlpha, icnAlpha, innAlpha, ianAlpha);

    final isNextRowUniform = identical(ipnAlpha, iccAlpha) &&
        identical(icnAlpha, iccAlpha) &&
        identical(innAlpha, iccAlpha) &&
        identical(ianAlpha, iccAlpha);

    final ipa = px < 0 || ay >= height ? icc : getPixelSafe(px, ay);
    final ica = ay >= height ? icc : getPixelSafe(x, ay);
    final ina = nx >= width || ay >= height ? icc : getPixelSafe(nx, ay);
    final iaa = ax >= width || ay >= height ? icc : getPixelSafe(ax, ay);

    final ipaAlpha = ipa.a;
    final icaAlpha = ica.a;
    final inaAlpha = ina.a;
    final iaaAlpha = iaa.a;
    final ia3 = cubic(dx, ipaAlpha, icaAlpha, inaAlpha, iaaAlpha);

    final isAfterRowUniform = identical(ipaAlpha, iccAlpha) &&
        identical(icaAlpha, iccAlpha) &&
        identical(inaAlpha, iccAlpha) &&
        identical(iaaAlpha, iccAlpha);

    final c3 = cubic(dy, ip3, ic3, in3, ia3);

    // getColor clamps only uint8: 16 and 32-bit and signed formats store
    // cubic overshoot modulo format range, so alpha 70120 of uint16 became
    // 4584
    final clamps = formatType != FormatType.float;
    final highest = maxChannelValue;
    final lowest = formatType == FormatType.int ? -highest - 1 : 0;

    // Image without alpha channel keeps plain blend, also with taps outside
    // image, which have alpha 0. Comparing 16 alphas cost 3% on uint16 RGB
    final isUniform = !hasAlpha ||
        (isPreviousRowUniform &&
            isCurrentRowUniform &&
            isNextRowUniform &&
            isAfterRowUniform);

    // Plain blend mixes RGB of transparent taps into visible ones, so taps
    // with different alpha are weighted by alpha
    if (!isUniform && c3 > 0) {
      final taps = [
        ipp, icp, inp, iap, ipc, icc, inc, iac, //
        ipn, icn, inn, ian, ipa, ica, ina, iaa
      ];

      return _weightedCubicColor(taps, dx, dy, c3, clamps, lowest, highest);
    }

    // Color rows computed before alpha check were discarded for mixed alpha:
    // uint16 cubic from 256x256 to 384x384 took 247 ms, and 124 ms after check
    final ip0 = cubic(dx, ipp.r, icp.r, inp.r, iap.r);
    final ip1 = cubic(dx, ipp.g, icp.g, inp.g, iap.g);
    final ip2 = cubic(dx, ipp.b, icp.b, inp.b, iap.b);

    final ic0 = cubic(dx, ipc.r, icc.r, inc.r, iac.r);
    final ic1 = cubic(dx, ipc.g, icc.g, inc.g, iac.g);
    final ic2 = cubic(dx, ipc.b, icc.b, inc.b, iac.b);

    final in0 = cubic(dx, ipn.r, icn.r, inn.r, ian.r);
    final in1 = cubic(dx, ipn.g, icn.g, inn.g, ian.g);
    final in2 = cubic(dx, ipn.b, icn.b, inn.b, ian.b);

    final ia0 = cubic(dx, ipa.r, ica.r, ina.r, iaa.r);
    final ia1 = cubic(dx, ipa.g, ica.g, ina.g, iaa.g);
    final ia2 = cubic(dx, ipa.b, ica.b, ina.b, iaa.b);

    final c0 = cubic(dy, ip0, ic0, in0, ia0);
    final c1 = cubic(dy, ip1, ic1, in1, ia1);
    final c2 = cubic(dy, ip2, ic2, in2, ia2);

    if (clamps) {
      final lowestValue = _asDouble(lowest);
      final highestValue = _asDouble(highest);

      return getColor(
          _limitDouble(_asDouble(c0), lowestValue, highestValue),
          _limitDouble(_asDouble(c1), lowestValue, highestValue),
          _limitDouble(_asDouble(c2), lowestValue, highestValue),
          _limitDouble(_asDouble(c3), lowestValue, highestValue));
    }

    // getColor clamps and converts for the image's format, so the samples are
    // passed through as they are: truncating here would floor a float format
    // image, whose channels run 0-1, to black.
    return getColor(c0, c1, c2, c3);
  }

  // Closure over locals of getPixelLinear moves them to heap context on every
  // call, which cost 5% on uint16 without mixed alpha, so weighted blend is
  // separate method
  Color _weightedLinearColor(Color center, Color right, Color below,
      Color diagonal, num fractionX, num fractionY, num alpha) {
    final centerAlpha = _asDouble(center.a);
    final rightAlpha = _asDouble(right.a);
    final belowAlpha = _asDouble(below.a);
    final diagonalAlpha = _asDouble(diagonal.a);
    final offsetX = _asDouble(fractionX);
    final offsetY = _asDouble(fractionY);
    final blendedAlpha = _asDouble(alpha);

    final red = alphaWeightedLinear(
        _asDouble(center.r),
        _asDouble(right.r),
        _asDouble(below.r),
        _asDouble(diagonal.r),
        centerAlpha,
        rightAlpha,
        belowAlpha,
        diagonalAlpha,
        offsetX,
        offsetY,
        blendedAlpha);

    final green = alphaWeightedLinear(
        _asDouble(center.g),
        _asDouble(right.g),
        _asDouble(below.g),
        _asDouble(diagonal.g),
        centerAlpha,
        rightAlpha,
        belowAlpha,
        diagonalAlpha,
        offsetX,
        offsetY,
        blendedAlpha);

    final blue = alphaWeightedLinear(
        _asDouble(center.b),
        _asDouble(right.b),
        _asDouble(below.b),
        _asDouble(diagonal.b),
        centerAlpha,
        rightAlpha,
        belowAlpha,
        diagonalAlpha,
        offsetX,
        offsetY,
        blendedAlpha);

    return getColor(red, green, blue, alpha);
  }

  @pragma('vm:prefer-inline')
  static double _asDouble(num value) =>
      value is int ? value.toDouble() : value as double;

  Color _weightedCubicColor(List<Color> taps, num fractionX, num fractionY,
      num alpha, bool clamps, num lowest, num highest) {
    final weights = Float64List(16);
    final colors = Float64List(16);
    var visible = 0;
    for (var i = 0; i < 16; ++i) {
      final tapAlpha = _asDouble(taps[i].a);
      weights[i] = tapAlpha;
      // Not > 0: signed and float alpha can be negative, and the negative
      // lobes then give a positive blended alpha with no positive tap, which
      // left no taps to limit to and an infinite color
      if (tapAlpha != 0) {
        visible |= 1 << i;
      }
    }

    final blendedAlpha = _asDouble(alpha);
    final referenceTap =
        cubicAlphaWeights(weights, _asDouble(fractionX), _asDouble(fractionY));

    for (var i = 0; i < 16; ++i) {
      colors[i] = _asDouble(taps[i].r);
    }

    // The negative lobes of the cubic can leave the blended alpha just
    // above 0, and dividing by it then gives colors far outside the taps'
    // own. Clamping integer formats to their range left uint16 colors 70% of
    // that range away from visible taps, so every format is kept to the
    // range of the visible taps.
    final red = _limitToTaps(
        alphaWeightedCubic(colors, weights, referenceTap, blendedAlpha),
        colors,
        visible);
    for (var i = 0; i < 16; ++i) {
      colors[i] = _asDouble(taps[i].g);
    }

    final green = _limitToTaps(
        alphaWeightedCubic(colors, weights, referenceTap, blendedAlpha),
        colors,
        visible);
    for (var i = 0; i < 16; ++i) {
      colors[i] = _asDouble(taps[i].b);
    }

    final blue = _limitToTaps(
        alphaWeightedCubic(colors, weights, referenceTap, blendedAlpha),
        colors,
        visible);
    if (!clamps) {
      return getColor(red, green, blue, alpha);
    }

    final lowestValue = _asDouble(lowest);
    final highestValue = _asDouble(highest);

    return getColor(red, green, blue,
        _limitDouble(blendedAlpha, lowestValue, highestValue));
  }

  /// [value] limited to the range of [colors] over the taps with non-zero
  /// alpha, which have their bit set in [visible]
  static double _limitToTaps(double value, Float64List colors, int visible) {
    var lowest = double.infinity;
    var highest = double.negativeInfinity;
    for (var i = 0; i < 16; ++i) {
      if (visible & (1 << i) != 0) {
        final c = colors[i];
        if (c < lowest) {
          lowest = c;
        }
        if (c > highest) {
          highest = c;
        }
      }
    }
    // The weighted path only runs with a positive blended alpha, so at least
    // one tap has non-zero alpha
    return _limitDouble(value, lowest, highest);
  }

  @pragma('vm:prefer-inline')
  static double _limitDouble(double value, double lowest, double highest) =>
      value < lowest
          ? lowest
          : value > highest
              ? highest
              : value;

  /// Set the color of the pixel at the given coordinates to the color of the
  /// given Color [c].
  void setPixel(int x, int y, Color c) {
    final p = palette;
    if (p != null) {
      data?.setPixelR(x, y, paletteIndexFor(p, c));
      return;
    }
    data?.setPixelRgba(x, y, c.r, c.g, c.b, c.a);
  }

  /// Set the index value for palette images, or the red channel otherwise.
  void setPixelIndex(int x, int y, num i) => data?.setPixelR(x, y, i);

  /// Set the red (or index) color channel of a pixel.
  void setPixelR(int x, int y, num i) => data?.setPixelR(x, y, i);

  /// Set the color of the [Pixel] at the given coordinates to the given
  /// color values [r], [g], [b].
  void setPixelRgb(int x, int y, num r, num g, num b) =>
      data?.setPixelRgb(x, y, r, g, b);

  /// Set the color of the [Pixel] at the given coordinates to the given
  /// color values [r], [g], [b], and [a].
  void setPixelRgba(int x, int y, num r, num g, num b, num a) =>
      data?.setPixelRgba(x, y, r, g, b, a);

  /// The maximum value of a pixel channel, based on the [format] of the image.
  /// If the image has a [palette], this will be the maximum value of a palette
  /// color channel. Float format images will have a maxChannelValue of 1.0,
  /// though they can have values above that.
  num get maxChannelValue => data?.maxChannelValue ?? 0;

  /// The maximum value of a palette index, based on the [format] of the image.
  /// This differs from [maxChannelValue] in that it will not be affected by
  /// the format of the [palette].
  num get maxIndexValue => data?.maxIndexValue ?? 0;

  /// Is true if this image format supports using a palette.
  bool get supportsPalette =>
      format == Format.uint1 ||
      format == Format.uint2 ||
      format == Format.uint4 ||
      format == Format.uint8 ||
      format == Format.uint16;

  /// Set all pixels in the image to the given [color]. If no color is provided
  /// the image will be initialized to 0.
  void clear([Color? color]) => data?.clear(color);

  /// Returns a new image in [format] with [numChannels] components per pixel.
  /// The format and channel count default to those of the source. By default
  /// palette indices are expanded to colors. New alpha defaults to full
  /// opacity. Supply [alpha] in the destination scale. On a matching layout an
  /// explicit alpha replaces existing alpha.
  ///
  /// Use [withPalette] for indexed storage when the colors fit the palette.
  /// Use `quantize` to reduce the color count first if needed.
  ///
  /// [noAnimation] stops after the first frame during conversion. If the
  /// layout already matches, the copy retains all frames. Use
  /// `clone(noAnimation: true)` first to guarantee a single frame.
  Image convert(
      {Format? format,
      int? numChannels,
      num? alpha,
      bool withPalette = false,
      bool noAnimation = false}) {
    format ??= this.format;
    numChannels ??= this.numChannels;
    final setAlpha = alpha != null;
    alpha ??= formatMaxValue[format];

    // Commented out because it causes problems converting a uint8 w/ palette
    // to a uint1 w/ palette
    /*if (withPalette &&
            (numChannels >= 4 ||
                !(format == Format.uint1 ||
                    format == Format.uint2 ||
                    format == Format.uint4 ||
                    (format == Format.uint8 && numChannels == 1))) ||
        (format.index < Format.uint8.index &&
            this.format.index >= Format.uint8.index)) {
      withPalette = false;
    }*/

    if (format == this.format &&
        numChannels == this.numChannels &&
        ((!withPalette && palette == null) ||
            (withPalette && palette != null))) {
      // Same format and number of channels
      final newImage = Image.from(this);
      // An explicitly provided alpha still needs to be applied to the
      // existing alpha channel.
      if (setAlpha && newImage.hasAlpha) {
        for (final frame in newImage.frames) {
          for (final p in frame) {
            p.a = alpha!;
          }
        }
      }
      return newImage;
    }

    Image? firstFrame;
    for (final frame in frames) {
      final newImage = Image(
          width: frame.width,
          height: frame.height,
          format: format,
          numChannels: numChannels,
          withPalette: withPalette,
          exif: frame._exif?.clone(),
          iccp: frame.iccProfile?.clone(),
          backgroundColor: frame.backgroundColor?.clone(),
          frameType: frame.frameType,
          loopCount: frame.loopCount,
          frameDuration: frame.frameDuration)
        ..textData = frame.textData != null
            ? Map<String, String>.from(frame.textData!)
            : null;

      if (firstFrame != null) {
        firstFrame.addFrame(newImage);
      } else {
        firstFrame = newImage;
      }

      final pal = newImage.palette;
      final f = newImage.palette?.format ?? format;
      if (pal != null) {
        final palHasAlpha = pal.numChannels == 2 || pal.numChannels > 3;
        final usedColors = <int, int>{};
        var numColors = 0;
        final op = frame.getPixel(0, 0);
        for (final np in newImage) {
          final nr = (op.rNormalized * 255).floor();
          final ng = (op.gNormalized * 255).floor();
          final nb = (op.bNormalized * 255).floor();
          final na = palHasAlpha ? (op.aNormalized * 255).floor() : 0;
          final h = rgbaToUint32(nr, ng, nb, na);
          if (usedColors.containsKey(h)) {
            np.index = usedColors[h]!;
          } else {
            usedColors[h] = numColors;
            np.index = numColors;
            // Not reused: a converted Pixel can still refer to the source
            // image, which converting into it would then modify.
            final c = convertColor(op,
                format: f, numChannels: numChannels, alpha: alpha);
            if (palHasAlpha) {
              pal.setRgba(numColors, c.r, c.g, c.b, c.a);
            } else {
              pal.setRgb(numColors, c.r, c.g, c.b);
            }
            numColors++;
          }
          op.moveNext();
        }
      } else if (!_expandPalette(frame, newImage, alpha)) {
        _convertPixels(frame, newImage, alpha);
      }

      if (noAnimation) {
        break;
      }
    }

    return firstFrame!;
  }

  static void _convertPixels(Image source, Image target, num? alpha) {
    final sourcePixel = source.getPixel(0, 0);

    for (final targetPixel in target) {
      convertColor(sourcePixel, to: targetPixel, alpha: alpha);
      sourcePixel.moveNext();
    }
  }

  /// Expands indices of [source] into [target] with table of converted palette
  /// colors: per-pixel conversion of 24 uint8 palette frames of 512x512 to
  /// RGBA takes 242 ms, and 13 ms with table
  static bool _expandPalette(Image source, Image target, num? alpha) {
    final indexData = source.data;
    final targetData = target.data;
    final palette = source.palette;

    if (indexData is! ImageDataUint8 ||
        targetData is! ImageDataUint8 ||
        palette == null ||
        palette.numColors == 0) {
      return false;
    }

    final numColors = palette.numColors < 256 ? palette.numColors : 256;
    final colors = Image(width: numColors, height: 1, palette: palette);
    final colorIndices = (colors.data! as ImageDataUint8).data;

    for (var i = 0; i < numColors; ++i) {
      colorIndices[i] = i;
    }

    final numChannels = targetData.numChannels;
    final converted =
        Image(width: numColors, height: 1, numChannels: numChannels);
    _convertPixels(colors, converted, alpha);

    final table = (converted.data! as ImageDataUint8).data;
    final indices = indexData.data;
    final output = targetData.data;
    // In-place resize shrinks width and height and keeps old buffer, so
    // indices.length can exceed pixel count
    final pixelCount = indexData.width * indexData.height;

    if (numChannels == 4) {
      for (var i = 0, offset = 0; i < pixelCount; ++i, offset += 4) {
        final index = indices[i];
        // Index outside palette is black or RangeError in _convertPixels,
        // and returning false keeps that result
        if (index >= numColors) {
          return false;
        }

        final entry = index * 4;
        output[offset] = table[entry];
        output[offset + 1] = table[entry + 1];
        output[offset + 2] = table[entry + 2];
        output[offset + 3] = table[entry + 3];
      }

      return true;
    }

    for (var i = 0, offset = 0; i < pixelCount; ++i) {
      final index = indices[i];
      if (index >= numColors) {
        return false;
      }

      final entry = index * numChannels;
      for (var k = 0; k < numChannels; ++k) {
        output[offset++] = table[entry + k];
      }
    }

    return true;
  }

  /// Add text metadata to the image.
  void addTextData(Map<String, String> data) {
    textData ??= {};
    for (final key in data.keys) {
      textData![key] = data[key]!;
    }
  }

  int _numPixelColors(
          Format
              format) => /*format == Format.uint1
      ? 2
      : format == Format.uint2
          ? 4
          : format == Format.uint4
              ? 16
              : format == Format.uint8
                  ? 256
                  :*/
      format == Format.uint16 ? 65536 : 256;

  Palette? _createPalette(
      Format format, Format paletteFormat, int numChannels) {
    switch (paletteFormat) {
      case Format.uint1:
        return null;
      case Format.uint2:
        return null;
      case Format.uint4:
        return null;
      case Format.uint8:
        return PaletteUint8(_numPixelColors(format), numChannels);
      case Format.uint16:
        return PaletteUint16(_numPixelColors(format), numChannels);
      case Format.uint32:
        return PaletteUint32(_numPixelColors(format), numChannels);
      case Format.int8:
        return PaletteInt8(_numPixelColors(format), numChannels);
      case Format.int16:
        return PaletteInt16(_numPixelColors(format), numChannels);
      case Format.int32:
        return PaletteInt32(_numPixelColors(format), numChannels);
      case Format.float16:
        return PaletteFloat16(_numPixelColors(format), numChannels);
      case Format.float32:
        return PaletteFloat32(_numPixelColors(format), numChannels);
      case Format.float64:
        return PaletteFloat64(_numPixelColors(format), numChannels);
    }
  }
}
