import '../color/color_uint8.dart';
import '../draw/blend_mode.dart';
import '../draw/composite_image.dart';
import '../draw/fill_rect.dart';
import '../exif/exif_data.dart';
import '../image/icc_profile.dart';
import '../image/image.dart';
import '../util/image_exception.dart';
import '../util/input_buffer.dart';
import '_guard_decode.dart';
import '_max_pixels.dart';
import 'decoder.dart';
import 'image_format.dart';
import 'webp/vp8.dart';
import 'webp/vp8l.dart';
import 'webp/webp_frame.dart';
import 'webp/webp_info.dart';

/// Decode a WebP formatted image. This supports lossless (vp8l), lossy (vp8),
/// lossy+alpha, and animated WebP images.
class WebPDecoder extends Decoder {
  InternalWebPInfo? _info;

  static final _transparent = ColorRgba8(0, 0, 0, 0);

  /// The maximum number of pixels (width * height) of the image, and of all
  /// the frames of a full animation decode. Larger images throw an
  /// [ImageException]. A value <= 0 disables the limit.
  int maxPixels = Decoder.defaultMaxPixels;

  WebPDecoder([List<int>? bytes]) {
    if (bytes != null) {
      startDecode(bytes);
    }
  }

  @override
  ImageFormat get format => ImageFormat.webp;

  WebPInfo? get info => _info;

  /// Is the given file a valid WebP image?
  @override
  bool isValidFile(List<int> bytes) {
    _input = InputBuffer(bytes);
    try {
      return _getHeader(_input!);
    } catch (_) {
      return false;
    }
  }

  /// How many frames are available to decode?
  ///
  /// You should have prepared the decoder by either passing the file bytes
  /// to the constructor, or calling getInfo.
  @override
  int numFrames() => (_info != null) ? _info!.numFrames : 0;

  /// Validate the file is a WebP image and get information about it.
  /// If the file is not a valid WebP image, null is returned.
  @override
  WebPInfo? startDecode(List<int> bytes) =>
      guardDecode(() => _startDecode(bytes));

  WebPInfo? _startDecode(List<int> bytes) {
    _input = InputBuffer(bytes);

    if (!_getHeader(_input!)) {
      return null;
    }

    _info = InternalWebPInfo();
    if (!_getInfo(_input!, _info)) {
      return null;
    }

    // The frames are decoded if the file says that it's an animation, also if
    // it has another image after them.
    if (_info!.hasAnimation) {
      _info!.format = WebPFormat.animated;
    }

    switch (_info!.format) {
      case WebPFormat.animated:
        checkPixels(_info!.width, _info!.height, maxPixels);
        for (final f in _info!.frames) {
          checkPixels(f.width, f.height, maxPixels);
          // The budget over all frames counts canvases, so a frame must fit
          // in one, as the format requires
          if (f.x + f.width > _info!.width || f.y + f.height > _info!.height) {
            throw ImageException('WebP frame ${f.width}x${f.height} at '
                '${f.x},${f.y} is outside the '
                '${_info!.width}x${_info!.height} canvas');
          }
        }
        _info!.numFrames = _info!.frames.length;
        return _info;
      case WebPFormat.lossless:
        _input!.offset = _info!.vp8Position;
        final vp8l = VP8L(_input!, _info!);
        if (!vp8l.decodeHeader()) {
          return null;
        }
        checkPixels(_info!.width, _info!.height, maxPixels);
        _info!.numFrames = _info!.frames.length;
        return _info;
      case WebPFormat.lossy:
        _input!.offset = _info!.vp8Position;
        final vp8 = VP8(_input!, _info!);
        if (!vp8.decodeHeader()) {
          return null;
        }
        checkPixels(_info!.width, _info!.height, maxPixels);
        _info!.numFrames = _info!.frames.length;
        return _info;
      case WebPFormat.undefined:
        throw ImageException("Unknown format for WebP");
    }
  }

  @override
  Image? decodeFrame(int frame) => guardDecode(() => _decodeFrameIndex(frame));

  Image? _decodeFrameIndex(int frame) {
    if (_input == null || _info == null) {
      return null;
    }

    if (_info!.hasAnimation) {
      if (frame >= _info!.frames.length || frame < 0) {
        return null;
      }

      final f = _info!.frames[frame] as InternalWebPFrame;
      final frameData = _input!.subset(f.frameSize, position: f.framePosition);

      return _decodeFrame(frameData,
          frame: frame, width: f.width, height: f.height);
    }

    if (_info!.format == WebPFormat.lossless) {
      final data = _input!.subset(_info!.vp8Size, position: _info!.vp8Position);
      return VP8L(data, _info!).decode();
    } else if (_info!.format == WebPFormat.lossy) {
      final data = _input!.subset(_info!.vp8Size, position: _info!.vp8Position);
      return VP8(data, _info!).decode();
    }

    return null;
  }

  /// Decode a WebP formatted file stored in [bytes] into an Image.
  /// If it's not a valid webp file, null is returned.
  @override
  Image? decode(List<int> bytes, {int? frame}) =>
      guardDecode(() => _decode(bytes, frame: frame));

  Image? _decode(List<int> bytes, {int? frame}) {
    if (startDecode(bytes) == null) {
      return null;
    }

    if (!_info!.hasAnimation || frame != null) {
      return decodeFrame(frame ?? 0);
    }

    Image? firstImage;
    Image? lastImage;
    // Not frames[i - 1]: an undecodable frame is skipped, and must not dispose
    // in place of the frame that was actually drawn
    WebPFrame? previous;
    // Each frame is composited to a full canvas, so check them all before
    // decoding any.
    PixelBudget(maxPixels).add(_info!.width, _info!.height, _info!.numFrames);
    for (var i = 0; i < _info!.numFrames; ++i) {
      _info!.frame = i;
      final frame = _info!.frames[i];
      final image = decodeFrame(i);
      if (image == null) {
        continue;
      }

      image.frameDuration = frame.duration;

      if (firstImage == null || lastImage == null) {
        firstImage = Image(
            width: _info!.width,
            height: _info!.height,
            numChannels: image.numChannels,
            format: image.format,
            frameDuration: image.frameDuration,
            // This canvas is built rather than decoded, so the file's own
            // fields have to be carried onto it or the round trip drops them
            loopCount: _info!.animLoopCount,
            backgroundColor: _info!.backgroundColor,
            exif: _exifOf(_info!),
            iccp: _iccProfileOf(_info!));
        lastImage = firstImage;
      } else {
        lastImage = Image.frameFrom(lastImage);

        // Disposal happens after its own frame is shown, so the previous frame
        // is the one that decides
        if (previous != null && previous.clearFrame) {
          // Clearing the whole canvas instead wipes the background of any
          // animation built from partial frames
          fillRect(lastImage,
              x1: previous.x,
              y1: previous.y,
              x2: previous.x + previous.width - 1,
              y2: previous.y + previous.height - 1,
              // libwebp clears to transparent, not to the ANIM color
              color: _transparent,
              // blending would turn a zero alpha fill into a no-op
              alphaBlend: false);
        }
      }

      // Image.from carries the previous frame's duration over, so take this
      // frame's from the chunk that actually holds it.
      lastImage.frameDuration = frame.duration;

      compositeImage(lastImage, image,
          dstX: frame.x,
          dstY: frame.y,
          blend: frame.blendFrame ? BlendMode.alpha : BlendMode.direct);

      // lastImage is firstImage here, already in frames[0]. addFrame declines
      // to add it twice but still sets frameIndex, numbering frame 0 as 1
      if (!identical(lastImage, firstImage)) {
        firstImage.addFrame(lastImage);
      }
      previous = frame;
    }

    return firstImage;
  }

  /// The chunk parser holds EXIF as a string of byte values, one code unit a
  /// byte
  static ExifData? _exifOf(WebPInfo info) => info.exif.isEmpty
      ? null
      : ExifData.fromInputBuffer(InputBuffer(info.exif.codeUnits));

  /// The ICCP chunk holds the profile inflated, so nothing to decompress
  static IccProfile? _iccProfileOf(WebPInfo info) {
    final iccp = info.iccp;
    return iccp == null
        ? null
        : IccProfile('ICC_PROFILE', IccProfileCompression.none, iccp);
  }

  /// Decodes the ANMF frame payload in [input], whose bitstream must be the
  /// [width] x [height] that was checked against maxPixels.
  Image? _decodeFrame(InputBuffer input,
      {required int frame, required int width, required int height}) {
    final webp = InternalWebPInfo();
    if (!_getInfo(input, webp)) {
      return null;
    }

    // A frame holds one bitstream, with an optional ALPH. Frames nested
    // inside it would be decoded at sizes nothing has checked.
    if (webp.hasAnimation ||
        webp.frames.isNotEmpty ||
        webp.format == WebPFormat.animated) {
      throw ImageException('WebP frame holds an animation');
    }

    final lossless = webp.format == WebPFormat.lossless;
    if (!lossless && webp.format != WebPFormat.lossy) {
      return null;
    }

    webp
      ..frame = frame
      ..numFrames = _info!.numFrames;

    InputBuffer bitstream() =>
        input.subset(webp.vp8Size, position: webp.vp8Position);

    // The decoders allocate from the bitstream's own size, so read it first
    // and refuse one that differs from the size that was checked
    final ok = lossless
        ? VP8L(bitstream(), webp).decodeHeader()
        : VP8(bitstream(), webp).decodeHeader();
    if (!ok) {
      return null;
    }
    if (webp.width != width || webp.height != height) {
      throw ImageException('WebP frame bitstream size '
          '${webp.width}x${webp.height} does not match its frame size '
          '${width}x$height');
    }
    checkPixels(width, height, maxPixels);
    return lossless
        ? VP8L(bitstream(), webp).decode()
        : VP8(bitstream(), webp).decode();
  }

  bool _getHeader(InputBuffer input) {
    // Validate the webp format header
    var tag = input.readString(4);
    if (tag != 'RIFF') {
      return false;
    }

    /*int fileSize =*/ input.readUint32();

    tag = input.readString(4);
    if (tag != 'WEBP') {
      return false;
    }

    return true;
  }

  bool _getInfo(InputBuffer input, InternalWebPInfo? webp) {
    while (!input.isEOS) {
      final tag = input.readString(4);
      final size = input.readUint32();
      // For odd sized chunks, there's a 1 byte padding at the end.
      final diskSize = ((size + 1) >> 1) << 1;
      final p = input.position;

      switch (tag) {
        case 'VP8X':
          if (!_getVp8xInfo(input, webp)) {
            return false;
          }
          break;
        case 'VP8 ':
          webp!
            ..vp8Position = input.position
            ..vp8Size = size
            ..format = WebPFormat.lossy;
          break;
        case 'VP8L':
          webp!
            ..vp8Position = input.position
            ..vp8Size = size
            ..format = WebPFormat.lossless;
          break;
        case 'ALPH':
          webp!.alphaData =
              InputBuffer(input.buffer, bigEndian: input.bigEndian);
          webp.alphaData!.offset = input.offset;
          webp.alphaSize = size;
          input.skip(diskSize);
          break;
        case 'ANIM':
          webp!.format = WebPFormat.animated;
          if (!_getAnimInfo(input, webp)) {
            return false;
          }
          break;
        case 'ANMF':
          if (!_getAnimFrameInfo(input, webp, size)) {
            return false;
          }
          break;
        case 'ICCP':
          webp!.iccp = input.readBytes(size).toUint8List();
          break;
        case 'EXIF':
          webp!.exif = input.readString(size);
          break;
        case 'XMP ':
          webp!.xmp = input.readString(size);
          break;
        default:
          //print('UNKNOWN WEBP TAG: $tag');
          input.skip(diskSize);
          break;
      }

      final remainder = diskSize - (input.position - p);
      if (remainder > 0) {
        input.skip(remainder);
      }
    }

    /// The alpha flag might not have been set, but it does in fact have alpha
    /// if there is an ALPH chunk.
    if (!webp!.hasAlpha) {
      webp.hasAlpha = webp.alphaData != null;
    }

    return webp.format != WebPFormat.undefined;
  }

  bool _getVp8xInfo(InputBuffer input, WebPInfo? webp) {
    final b = input.readByte();
    if ((b & 0xc0) != 0) {
      return false;
    }
    //int icc = (b >> 5) & 0x1;
    final alpha = (b >> 4) & 0x1;
    //int exif = (b >> 3) & 0x1;
    //int xmp = (b >> 2) & 0x1;
    final anim = (b >> 1) & 0x1;

    if (b & 0x1 != 0) {
      return false;
    }

    if (input.readUint24() != 0) {
      return false;
    }
    final w = input.readUint24() + 1;
    final h = input.readUint24() + 1;

    webp!.width = w;
    webp
      ..height = h
      ..hasAnimation = anim != 0
      ..hasAlpha = alpha != 0;

    return true;
  }

  bool _getAnimInfo(InputBuffer input, WebPInfo webp) {
    final c = input.readUint32();
    // Blue, green, red, alpha in that byte order, read little endian, so blue
    // arrives in the low byte.
    final b = c & 0xff;
    final g = (c >> 8) & 0xff;
    final r = (c >> 16) & 0xff;
    final a = (c >> 24) & 0xff;
    webp
      ..backgroundColor = ColorRgba8(r, g, b, a)
      ..animLoopCount = input.readUint16();
    return true;
  }

  bool _getAnimFrameInfo(InputBuffer input, WebPInfo? webp, int size) {
    final frame = InternalWebPFrame(input, size);
    if (!frame.isValid) {
      return false;
    }
    webp!.frames.add(frame);
    return true;
  }

  InputBuffer? _input;
}
