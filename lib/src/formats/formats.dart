import 'dart:typed_data';

import '../exif/exif_data.dart';
import '../filter/dither_image.dart';
import '../image/image.dart';
import '../util/file_access.dart';
import 'bmp_decoder.dart';
import 'bmp_encoder.dart';
import 'cur_encoder.dart';
import 'decoder.dart';
import 'encoder.dart';
import 'exr_decoder.dart';
import 'farbfeld_decoder.dart';
import 'farbfeld_encoder.dart';
import 'gif_decoder.dart';
import 'gif_encoder.dart';
import 'ico_decoder.dart';
import 'ico_encoder.dart';
import 'image_format.dart';
import 'jpeg/jpeg_util.dart';
import 'jpeg_decoder.dart';
import 'jpeg_encoder.dart';
import 'png/png_info.dart';
import 'png_decoder.dart';
import 'png_encoder.dart';
import 'pnm_decoder.dart';
import 'psd_decoder.dart';
import 'pvr_decoder.dart';
import 'pvr_encoder.dart';
import 'tga_decoder.dart';
import 'tga_encoder.dart';
import 'tiff_decoder.dart';
import 'tiff_encoder.dart';
import 'webp_decoder.dart';
import 'webp_encoder.dart';

/// Returns a decoder for the extension of [name], ignoring case, or null for
/// an unknown extension. The file is never opened.
Decoder? findDecoderForNamedImage(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) {
    return JpegDecoder();
  }
  if (n.endsWith('.png')) {
    return PngDecoder();
  }
  if (n.endsWith('.tga')) {
    return TgaDecoder();
  }
  if (n.endsWith('.webp')) {
    return WebPDecoder();
  }
  if (n.endsWith('.gif')) {
    return GifDecoder();
  }
  if (n.endsWith('.tif') || n.endsWith('.tiff')) {
    return TiffDecoder();
  }
  if (n.endsWith('.psd')) {
    return PsdDecoder();
  }
  if (n.endsWith('.exr')) {
    return ExrDecoder();
  }
  if (n.endsWith('.bmp')) {
    return BmpDecoder();
  }
  if (n.endsWith('.ico')) {
    return IcoDecoder();
  }
  if (n.endsWith('.pvr')) {
    return PvrDecoder();
  }
  if (n.endsWith('.pnm') ||
      n.endsWith('.pbm') ||
      n.endsWith('.pgm') ||
      n.endsWith('.ppm')) {
    return PnmDecoder();
  }
  if (n.endsWith('.ff')) {
    return FarbfeldDecoder();
  }
  return null;
}

/// Returns an encoder for the extension of [name], ignoring case, or null if
/// the format cannot be written. The file is never opened.
Encoder? findEncoderForNamedImage(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) {
    return JpegEncoder();
  }
  if (n.endsWith('.png')) {
    return PngEncoder();
  }
  if (n.endsWith('.tga')) {
    return TgaEncoder();
  }
  if (n.endsWith('.gif')) {
    return GifEncoder();
  }
  if (n.endsWith('.tif') || n.endsWith('.tiff')) {
    return TiffEncoder();
  }
  if (n.endsWith('.bmp')) {
    return BmpEncoder();
  }
  if (n.endsWith('.ico')) {
    return IcoEncoder();
  }
  if (n.endsWith('.cur')) {
    return CurEncoder();
  }
  if (n.endsWith('.pvr')) {
    return PvrEncoder();
  }
  if (n.endsWith('.webp')) {
    return WebPEncoder();
  }
  if (n.endsWith('.ff')) {
    return FarbfeldEncoder();
  }
  return null;
}

/// Detects the format of [data] from its contents. Returns
/// [ImageFormat.invalid] if no decoder recognizes the bytes.
ImageFormat findFormatForData(List<int> data) {
  final decoder = findDecoderForData(data);
  if (decoder == null) {
    return ImageFormat.invalid;
  }
  return decoder.format;
}

/// Return an [Encoder] that can encode an image to the same format as the
/// given [data]. Returns null if the data isn't a recognized image format,
/// or if that format does not have an encoder.
Encoder? findEncoderForData(List<int> data) {
  switch (findFormatForData(data)) {
    case ImageFormat.bmp:
      return BmpEncoder();
    case ImageFormat.farbfeld:
      return FarbfeldEncoder();
    case ImageFormat.gif:
      return GifEncoder();
    case ImageFormat.ico:
      return IcoEncoder();
    case ImageFormat.jpg:
      return JpegEncoder();
    case ImageFormat.png:
      return PngEncoder();
    case ImageFormat.pvr:
      return PvrEncoder();
    case ImageFormat.tga:
      return TgaEncoder();
    case ImageFormat.tiff:
      return TiffEncoder();
    case ImageFormat.webp:
      return WebPEncoder();
    default:
      return null;
  }
}

/// Creates a decoder for [format], or returns null if the format has no
/// decoder.
Decoder? createDecoderForFormat(ImageFormat format) {
  switch (format) {
    case ImageFormat.bmp:
      return BmpDecoder();
    case ImageFormat.exr:
      return ExrDecoder();
    case ImageFormat.farbfeld:
      return FarbfeldDecoder();
    case ImageFormat.gif:
      return GifDecoder();
    case ImageFormat.ico:
      return IcoDecoder();
    case ImageFormat.jpg:
      return JpegDecoder();
    case ImageFormat.png:
      return PngDecoder();
    case ImageFormat.pnm:
      return PnmDecoder();
    case ImageFormat.psd:
      return PsdDecoder();
    case ImageFormat.pvr:
      return PvrDecoder();
    case ImageFormat.tga:
      return TgaDecoder();
    case ImageFormat.tiff:
      return TiffDecoder();
    case ImageFormat.webp:
      return WebPDecoder();
    default:
      return null;
  }
}

/// Returns the first decoder that recognizes [data], or null if none does. A
/// matching signature does not guarantee a complete or valid image. When the
/// format is known, use its decoder directly to skip detection.
Decoder? findDecoderForData(List<int> data) {
  // The various decoders will be creating a Uint8List for their InputStream
  // if the data isn't already that type, so do it once here to avoid having
  // to do it multiple times.
  final bytes = data is Uint8List ? data : Uint8List.fromList(data);

  final jpg = JpegDecoder();
  if (jpg.isValidFile(bytes)) {
    return jpg;
  }

  final png = PngDecoder();
  if (png.isValidFile(bytes)) {
    return png;
  }

  final gif = GifDecoder();
  if (gif.isValidFile(bytes)) {
    return gif;
  }

  final webp = WebPDecoder();
  if (webp.isValidFile(bytes)) {
    return webp;
  }

  final tiff = TiffDecoder();
  if (tiff.isValidFile(bytes)) {
    return tiff;
  }

  final psd = PsdDecoder();
  if (psd.isValidFile(bytes)) {
    return psd;
  }

  final exr = ExrDecoder();
  if (exr.isValidFile(bytes)) {
    return exr;
  }

  final bmp = BmpDecoder();
  if (bmp.isValidFile(bytes)) {
    return bmp;
  }

  final farbfeld = FarbfeldDecoder();
  if (farbfeld.isValidFile(bytes)) {
    return farbfeld;
  }

  // Probe PNM before TGA. PnmDecoder.isValidFile requires an exact P1-P6 magic
  // token, while TGA has no magic bytes and its validation only checks the
  // pixel depth and colormap fields, so a binary PNM header can satisfy it and
  // the TGA reader then overruns (#744). The strictly identified format wins.
  final pnm = PnmDecoder();
  if (pnm.isValidFile(bytes)) {
    return pnm;
  }

  final tga = TgaDecoder();
  if (tga.isValidFile(bytes)) {
    return tga;
  }

  final ico = IcoDecoder();
  if (ico.isValidFile(bytes)) {
    return ico;
  }

  final pvr = PvrDecoder();
  if (pvr.isValidFile(bytes)) {
    return pvr;
  }

  return null;
}

/// Detects the format of [data] and returns its decoded pixels.
///
/// Pass a zero-based [frame] to request one frame. For animations this may be
/// a partial update. Omit it to decode the whole animation.
///
/// Returns null if no decoder recognizes the data or decoding fails. Corrupt
/// or oversized images can throw an `ImageException`. Use a specific decoder
/// such as [decodeJpg] to skip format detection.
///
/// ```dart
/// final decoded = img.decodeImage(bytes);
/// ```
Image? decodeImage(Uint8List data, {int? frame}) {
  final decoder = findDecoderForData(data);
  return decoder?.decode(data, frame: frame);
}

/// Decodes [data] using the extension of [path] without opening the file.
///
/// An unknown extension falls back to [decodeImage]. A recognized extension
/// selects a single decoder, even if it returns null or throws. Pass [frame]
/// to request one zero-based frame.
Image? decodeNamedImage(String path, Uint8List data, {int? frame}) {
  final decoder = findDecoderForNamedImage(path);
  if (decoder != null) {
    return decoder.decode(data, frame: frame);
  }
  return decodeImage(data, frame: frame);
}

/// Reads [path] and decodes it, trying the file extension first.
///
/// An unknown extension or a null result falls back to [decodeImage]. A
/// decoder exception propagates immediately. Pass [frame] to request one
/// zero-based frame.
///
/// Returns null on the web or if decoding returns no image. File errors and
/// `ImageException` from corrupt or oversized images propagate.
Future<Image?> decodeImageFile(String path, {int? frame}) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }

  final decoder = findDecoderForNamedImage(path);
  if (decoder != null) {
    return decoder.decode(bytes, frame: frame) ??
        decodeImage(bytes, frame: frame);
  }

  return decodeImage(bytes, frame: frame);
}

/// Encode the [image] to the format determined by the file extension of [path].
/// If a format wasn't able to be identified, null will be returned.
/// Otherwise the encoded format bytes of the image will be returned.
Uint8List? encodeNamedImage(String path, Image image) {
  final encoder = findEncoderForNamedImage(path);
  if (encoder == null) {
    return null;
  }
  return encoder.encode(image);
}

/// Encodes [image] using the extension of [path] and writes it to disk.
///
/// Returns true on success, or false on the web or for an unsupported
/// extension. Encoding and file system errors propagate. Use a specific writer
/// such as [encodeJpgFile] to set format options.
Future<bool> encodeImageFile(String path, Image image) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final encoder = findEncoderForNamedImage(path);
  if (encoder == null) {
    return false;
  }
  final bytes = encoder.encode(image);
  return writeFile(path, bytes);
}

/// Decodes JPEG [bytes] to RGB, applying the EXIF orientation.
///
/// Use [scale] of 2, 4 or 8 to decode a smaller preview directly. The default
/// is full size (1). Other values throw `ArgumentError`. [maxPixels] limits
/// the original pixel count before scaling and defaults to
/// [Decoder.defaultMaxPixels].
///
/// Check for null on failure. Invalid or oversized data can throw an
/// `ImageException`.
///
/// ```dart
/// final preview = img.decodeJpg(bytes, scale: 4);
/// ```
Image? decodeJpg(Uint8List bytes, {int? maxPixels, int scale = 1}) =>
    JpegDecoder(maxPixels: maxPixels, scale: scale).decode(bytes);

/// Reads JPEG data from [path] and decodes it with [decodeJpg].
///
/// [scale] and [maxPixels] work as in [decodeJpg]. Returns null on the web or
/// if the decoder returns no image. File and decoding exceptions propagate.
Future<Image?> decodeJpgFile(String path,
    {int? maxPixels, int scale = 1}) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return JpegDecoder(maxPixels: maxPixels, scale: scale).decode(bytes);
}

/// Returns JPEG bytes for [image]. Only one frame is written.
///
/// [quality] runs from 1 to 100. Try 85 for photos. [chroma] defaults to full
/// color resolution. Use `JpegChroma.yuv420` to save space by reducing color
/// detail. Transparent pixels are blended over the image background or white.
///
/// An empty image throws an `ImageException`.
///
/// ```dart
/// final jpeg = img.encodeJpg(image, quality: 85);
/// ```
Uint8List encodeJpg(
  Image image, {
  int quality = 100,
  JpegChroma chroma = JpegChroma.yuv444,
}) =>
    JpegEncoder(quality: quality).encode(image, chroma: chroma);

/// Writes [image] to [path] as JPEG using [encodeJpg].
///
/// [quality] (1 to 100) and [chroma] control detail and file size. Returns
/// true on success or false on the web. Encoding and file errors propagate.
Future<bool> encodeJpgFile(
  String path,
  Image image, {
  int quality = 100,
  JpegChroma chroma = JpegChroma.yuv444,
}) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = JpegEncoder(quality: quality).encode(image, chroma: chroma);
  return writeFile(path, bytes);
}

/// Decode only the [ExifData] from a JPEG file, returning null if it was
/// unable to.
ExifData? decodeJpgExif(Uint8List jpeg) {
  try {
    return JpegUtil().decodeExif(jpeg);
  } catch (_) {
    return null;
  }
}

/// Inject [ExifData] into a JPEG file, replacing any existing EXIF data.
/// The new JPEG file bytes will be returned, otherwise null if there was an
/// issue.
Uint8List? injectJpgExif(Uint8List jpeg, ExifData exif) {
  try {
    return JpegUtil().injectExif(exif, jpeg);
  } catch (_) {
    return null;
  }
}

/// Decodes PNG [bytes], compositing animation frames onto the canvas.
///
/// Pass a zero-based [frame] to decode only the stored update, which may be
/// smaller than the canvas and omit pixels from earlier frames.
///
/// Check for null on failure. Invalid or oversized data can throw an
/// `ImageException`.
Image? decodePng(Uint8List bytes, {int? frame}) =>
    PngDecoder().decode(bytes, frame: frame);

/// Reads PNG data from [path] and decodes it with [decodePng].
///
/// Returns null on the web or if the decoder returns no image. File and
/// decoding exceptions propagate.
Future<Image?> decodePngFile(String path) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return PngDecoder().decode(bytes);
}

/// Returns losslessly compressed PNG bytes for [image].
///
/// [level] controls compression effort from 0 to 9 and [filter] predicts pixel
/// values before compression. Neither changes the image quality. [cicpData]
/// adds color information without converting the pixels.
///
/// Animations become APNG unless [singleFrame] is true. For a sequence of
/// differently sized icons the largest is used by default.
///
/// An empty image throws an `ImageException`.
///
/// ```dart
/// final still = img.encodePng(image, singleFrame: true);
/// ```
Uint8List encodePng(Image image,
        {bool singleFrame = false,
        int level = 6,
        PngFilter filter = PngFilter.paeth,
        PngCicpData? cicpData}) =>
    PngEncoder(filter: filter, level: level, cicpData: cicpData)
        .encode(image, singleFrame: singleFrame);

/// Writes [image] to [path] as PNG using [encodePng].
///
/// [singleFrame] selects a still image. [level] (0 to 9) and [filter] control
/// compression. Returns true on success or false on the web. Encoding and file
/// errors propagate.
Future<bool> encodePngFile(String path, Image image,
    {bool singleFrame = false,
    int level = 6,
    PngFilter filter = PngFilter.paeth}) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = PngEncoder(level: level, filter: filter)
      .encode(image, singleFrame: singleFrame);
  return writeFile(path, bytes);
}

/// Decodes farbfeld [bytes] into 16-bit RGBA pixels.
///
/// Check for null on failure. Invalid or oversized data can throw an
/// `ImageException`.
Image? decodeFarbfeld(Uint8List bytes) => FarbfeldDecoder().decode(bytes);

/// Reads farbfeld data from [path] and decodes it with [decodeFarbfeld].
///
/// Returns null on the web or if the decoder returns no image. File and
/// decoding exceptions propagate.
Future<Image?> decodeFarbfeldFile(String path) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return FarbfeldDecoder().decode(bytes);
}

/// Returns farbfeld bytes for [image], storing 16 bits per RGBA channel.
///
/// An empty image throws an `ImageException`.
Uint8List encodeFarbfeld(Image image) => FarbfeldEncoder().encode(image);

/// Writes [image] to [path] as farbfeld using [encodeFarbfeld].
///
/// Returns true on success or false on the web. Encoding and file errors
/// propagate.
Future<bool> encodeFarbfeldFile(String path, Image image) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = FarbfeldEncoder().encode(image);
  return writeFile(path, bytes);
}

/// Decodes PBM, PGM or PPM [bytes] as a portable anymap.
///
/// Check for null on failure. Invalid or oversized data can throw an
/// `ImageException`.
Image? decodePnm(Uint8List bytes) => PnmDecoder().decode(bytes);

/// Reads PNM data from [path] and decodes it with [decodePnm].
///
/// Returns null on the web or if the decoder returns no image. File and
/// decoding exceptions propagate.
Future<Image?> decodePnmFile(String path) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return PnmDecoder().decode(bytes);
}

/// Decodes Targa [bytes]. TGA stores one image, so leave [frame] unset.
///
/// Check for null on failure. Invalid or oversized data can throw an
/// `ImageException`.
Image? decodeTga(Uint8List bytes, {int? frame}) =>
    TgaDecoder().decode(bytes, frame: frame);

/// Reads TGA data from [path] and decodes it with [decodeTga].
///
/// Returns null on the web or if the decoder returns no image. File and
/// decoding exceptions propagate.
Future<Image?> decodeTgaFile(String path) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return TgaDecoder().decode(bytes);
}

/// Returns uncompressed Targa bytes for [image], using 24-bit RGB or 32-bit
/// RGBA when an alpha channel is present.
///
/// An empty image throws an `ImageException`.
Uint8List encodeTga(Image image) => TgaEncoder().encode(image);

/// Writes [image] to [path] as TGA using [encodeTga].
///
/// Returns true on success or false on the web. Encoding and file errors
/// propagate.
Future<bool> encodeTgaFile(String path, Image image) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = TgaEncoder().encode(image);
  return writeFile(path, bytes);
}

/// Decodes WebP [bytes], compositing animation frames onto the canvas.
///
/// Pass a zero-based [frame] to decode only the stored update, which may be
/// smaller than the canvas and omit pixels from earlier frames.
///
/// Check for null on failure. Invalid or oversized data can throw an
/// `ImageException`.
Image? decodeWebP(Uint8List bytes, {int? frame}) =>
    WebPDecoder().decode(bytes, frame: frame);

/// Reads WebP data from [path] and decodes it with [decodeWebP].
///
/// Set [frame] to a zero-based index to read just the stored update, which
/// can be smaller than the full canvas.
/// Returns null on the web or if the decoder returns no image. File and
/// decoding exceptions propagate.
Future<Image?> decodeWebPFile(String path, {int? frame}) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return WebPDecoder().decode(bytes, frame: frame);
}

/// Encode an image to the WebP format.
///
/// With [lossless] enabled by default, [quality], [method] and [alphaQuality]
/// are ignored. For photos where a smaller file matters, try lossy compression
/// at quality 75.
///
/// ```dart
/// // Photographs and screenshots, where WebP replaces JPEG.
/// final webp = img.encodeWebP(image, lossless: false, quality: 75, method: 6);
/// ```
///
/// [quality] is 0 to 100 and says how much may be discarded. The scale is the
/// encoder's own and does not line up with JPEG's, so a JPEG at 75 and a WebP
/// at 75 are not the same request; compare them by the size and fidelity they
/// actually produce. 75 is the usual choice, and above about 90 the file grows
/// very steeply for very little: on one corpus of screenshots, 90 was twice
/// the bytes of 75 and 100 was four times, for 3 and 4.5 dB.
///
/// [method] is 0 to 6 and says how hard to look for a good coding. It trades
/// encoding time against size at a fixed quality, and the two settings are
/// independent: measured across qualities 40, 60 and 75 the effect was the
/// same at each, roughly
///
/// - 0 to 1: about 20% larger, four times faster. For encoding on demand.
/// - 4 (the default): a reasonable middle.
/// - 6: about 5% smaller, twice the time. Worth it for a batch job, where the
///   difference is seconds over a whole run.
///
/// [alphaQuality] and [exact] only do anything when the image has
/// transparency; see [WebPEncoder] for what they mean. Clearing [exact] drops
/// the color under fully transparent pixels, worth 15-20% on an image with
/// large transparent areas.
///
/// An image with more than one frame is written as an animation unless
/// [singleFrame] asks for just the first, and a frame larger than the canvas
/// is refused.
Uint8List encodeWebP(Image image,
        {bool singleFrame = false,
        bool exact = true,
        bool lossless = true,
        int quality = 75,
        int method = 4,
        int alphaQuality = 100}) =>
    WebPEncoder(
            exact: exact,
            lossless: lossless,
            quality: quality,
            method: method,
            alphaQuality: alphaQuality)
        .encode(image, singleFrame: singleFrame);

/// Writes [image] to [path] as WebP using [encodeWebP].
///
/// Set [lossless] to false to use [quality], [method] and [alphaQuality].
/// [exact] preserves color under transparent pixels. Use [singleFrame] for a
/// still image. Returns true on success or false on the web. Encoding and file
/// errors propagate.
Future<bool> encodeWebPFile(String path, Image image,
    {bool singleFrame = false,
    bool exact = true,
    bool lossless = true,
    int quality = 75,
    int method = 4,
    int alphaQuality = 100}) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = WebPEncoder(
          exact: exact,
          lossless: lossless,
          quality: quality,
          method: method,
          alphaQuality: alphaQuality)
      .encode(image, singleFrame: singleFrame);
  return writeFile(path, bytes);
}

/// Decodes GIF [bytes], compositing animation frames onto the canvas.
///
/// Pass a zero-based [frame] to decode only the stored update, which may be
/// smaller than the canvas and omit pixels from earlier frames.
///
/// Check for null on failure. Invalid or oversized data can throw an
/// `ImageException`.
Image? decodeGif(Uint8List bytes, {int? frame}) =>
    GifDecoder().decode(bytes, frame: frame);

/// Reads GIF data from [path] and decodes it with [decodeGif].
///
/// Set [frame] to a zero-based index to read just the stored update, which
/// can be smaller than the full canvas.
/// Returns null on the web or if the decoder returns no image. File and
/// decoding exceptions propagate.
Future<Image?> decodeGifFile(String path, {int? frame}) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return GifDecoder().decode(bytes, frame: frame);
}

/// Returns GIF bytes for [image], using a palette of up to 256 colors.
///
/// Set [singleFrame] to write just the first frame. For animations set
/// `image.loopCount` (0 loops forever). The [repeat] argument is currently
/// ignored.
///
/// [samplingFactor] controls the speed and accuracy of palette training.
/// Higher values sample fewer pixels. [dither] distributes color error.
/// [ditherScanOrder] overrides the older [ditherSerpentine] flag.
///
/// An empty image throws an `ImageException`.
Uint8List encodeGif(
  Image image, {
  bool singleFrame = false,
  int repeat = 0,
  int samplingFactor = 10,
  DitherKernel dither = DitherKernel.floydSteinberg,
  // Use ditherScanOrder: DitherScanOrder.serpentine instead.
  bool ditherSerpentine = false,
  DitherScanOrder? ditherScanOrder,
}) =>
    GifEncoder(
            samplingFactor: samplingFactor,
            dither: dither,
            ditherScanOrder: ditherScanOrder ??
                (ditherSerpentine
                    ? DitherScanOrder.serpentine
                    : DitherScanOrder.raster))
        .encode(image, singleFrame: singleFrame);

/// Writes [image] to [path] as GIF using [encodeGif].
///
/// [singleFrame] selects a still image. Set `image.loopCount` for repeats as
/// [repeat] is ignored. [samplingFactor], [dither], [ditherScanOrder] and the
/// legacy [ditherSerpentine] control palette conversion. Returns true on
/// success or false on the web. Encoding and file errors propagate.
Future<bool> encodeGifFile(
  String path,
  Image image, {
  bool singleFrame = false,
  int repeat = 0,
  int samplingFactor = 10,
  DitherKernel dither = DitherKernel.floydSteinberg,
  // Use ditherScanOrder: DitherScanOrder.serpentine instead.
  bool ditherSerpentine = false,
  DitherScanOrder? ditherScanOrder,
}) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = GifEncoder(
          samplingFactor: samplingFactor,
          dither: dither,
          ditherScanOrder: ditherScanOrder ??
              (ditherSerpentine
                  ? DitherScanOrder.serpentine
                  : DitherScanOrder.raster))
      .encode(image, singleFrame: singleFrame);
  return writeFile(path, bytes);
}

/// Decodes the pages of TIFF [bytes] as frames. Set [frame] to a zero-based
/// page number to read only that page.
///
/// Check for null on failure. Invalid or oversized data can throw an
/// `ImageException`.
Image? decodeTiff(Uint8List bytes, {int? frame}) =>
    TiffDecoder().decode(bytes, frame: frame);

/// Reads TIFF data from [path] and decodes it with [decodeTiff].
///
/// Set [frame] to a zero-based page number to read only that page.
/// Returns null on the web or if the decoder returns no image. File and
/// decoding exceptions propagate.
Future<Image?> decodeTiffFile(String path, {int? frame}) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return TiffDecoder().decode(bytes, frame: frame);
}

/// Returns uncompressed TIFF bytes for [image], one page per frame.
///
/// Set [singleFrame] to encode just the first page. The encoder copies image
/// directory tags and converts some formats, including floating-point samples,
/// to 8 bits.
///
/// An empty image throws an `ImageException`.
Uint8List encodeTiff(Image image, {bool singleFrame = false}) =>
    TiffEncoder().encode(image, singleFrame: singleFrame);

/// Writes [image] to [path] as TIFF using [encodeTiff].
///
/// [singleFrame] writes just the first frame. Returns true on success or false
/// on the web. Encoding and file errors propagate.
Future<bool> encodeTiffFile(String path, Image image,
    {bool singleFrame = false}) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = TiffEncoder().encode(image, singleFrame: singleFrame);
  return writeFile(path, bytes);
}

/// Decodes Photoshop [bytes] to a composite image. Use `PsdImage` to inspect
/// individual layers.
///
/// Check for null on failure. Invalid or oversized data can throw an
/// `ImageException`.
Image? decodePsd(Uint8List bytes) => PsdDecoder().decode(bytes);

/// Reads Photoshop PSD data from [path] and decodes it with [decodePsd].
///
/// Returns null on the web or if the decoder returns no image. File and
/// decoding exceptions propagate.
Future<Image?> decodePsdFile(String path) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return PsdDecoder().decode(bytes);
}

/// Decodes OpenEXR [bytes] to a high dynamic range image. Values may exceed
/// 1.0. Tone map the result before displaying it as an 8-bit image.
///
/// Check for null on failure. Invalid or oversized data can throw an
/// `ImageException`.
Image? decodeExr(Uint8List bytes) => ExrDecoder().decode(bytes);

/// Reads OpenEXR data from [path] and decodes it with [decodeExr].
///
/// Returns null on the web or if the decoder returns no image. File and
/// decoding exceptions propagate.
Future<Image?> decodeExrFile(String path) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return ExrDecoder().decode(bytes);
}

/// Decodes Windows bitmap [bytes]. Use [BmpDecoder] directly to request RGBA
/// output with `forceRgba`.
///
/// Check for null on failure. Invalid or oversized data can throw an
/// `ImageException`.
Image? decodeBmp(Uint8List bytes) => BmpDecoder().decode(bytes);

/// Reads BMP data from [path] and decodes it with [decodeBmp].
///
/// Returns null on the web or if the decoder returns no image. File and
/// decoding exceptions propagate.
Future<Image?> decodeBmpFile(String path) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return BmpDecoder().decode(bytes);
}

/// Returns BMP bytes for [image]. The encoder chooses the bit depth from the
/// pixel format and channel count.
///
/// An empty image throws an `ImageException`.
Uint8List encodeBmp(Image image) => BmpEncoder().encode(image);

/// Writes [image] to [path] as BMP using [encodeBmp].
///
/// Returns true on success or false on the web. Encoding and file errors
/// propagate.
Future<bool> encodeBmpFile(String path, Image image) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = BmpEncoder().encode(image);
  return writeFile(path, bytes);
}

/// Returns Windows cursor bytes for [image] with the hot spot at (0, 0). Use
/// [CurEncoder] to choose a different click position.
///
/// Each frame is a separate entry unless [singleFrame] selects only the first.
/// Either dimension exceeding 256 pixels throws an `ImageException`.
///
/// An empty image throws an `ImageException`.
Uint8List encodeCur(Image image, {bool singleFrame = false}) =>
    CurEncoder().encode(image, singleFrame: singleFrame);

/// Writes [image] to [path] as CUR using [encodeCur].
///
/// [singleFrame] writes just the first frame. Returns true on success or false
/// on the web. Encoding and file errors propagate.
Future<bool> encodeCurFile(String path, Image image,
    {bool singleFrame = false}) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = CurEncoder().encode(image, singleFrame: singleFrame);
  return writeFile(path, bytes);
}

/// Decodes the icon sizes in [bytes] as frames, which may differ in size. Pass
/// the zero-based [frame] to read just one size.
///
/// Check for null on failure. Invalid or oversized data can throw an
/// `ImageException`.
Image? decodeIco(Uint8List bytes, {int? frame}) =>
    IcoDecoder().decode(bytes, frame: frame);

/// Reads ICO data from [path] and decodes it with [decodeIco].
///
/// Set [frame] to a zero-based index to read just one icon size.
/// Returns null on the web or if the decoder returns no image. File and
/// decoding exceptions propagate.
Future<Image?> decodeIcoFile(String path, {int? frame}) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return IcoDecoder().decode(bytes, frame: frame);
}

/// Returns Windows icon bytes for [image], storing each size as a PNG.
///
/// Each frame is a separate entry unless [singleFrame] selects only the first.
/// Either dimension exceeding 256 pixels throws an `ImageException`.
///
/// An empty image throws an `ImageException`.
Uint8List encodeIco(Image image, {bool singleFrame = false}) =>
    IcoEncoder().encode(image, singleFrame: singleFrame);

/// Writes [image] to [path] as ICO using [encodeIco].
///
/// [singleFrame] writes just the first frame. Returns true on success or false
/// on the web. Encoding and file errors propagate.
Future<bool> encodeIcoFile(String path, Image image,
    {bool singleFrame = false}) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = IcoEncoder().encode(image, singleFrame: singleFrame);
  return writeFile(path, bytes);
}

/// Decodes PowerVR texture [bytes]. Leave [frame] unset for the single texture
/// image.
///
/// Check for null on failure. Invalid or oversized data can throw an
/// `ImageException`.
Image? decodePvr(Uint8List bytes, {int? frame}) =>
    PvrDecoder().decode(bytes, frame: frame);

/// Reads PVR data from [path] and decodes it with [decodePvr].
///
/// The decoder reads a single texture and ignores [frame].
/// Returns null on the web or if the decoder returns no image. File and
/// decoding exceptions propagate.
Future<Image?> decodePvrFile(String path, {int? frame}) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return PvrDecoder().decode(bytes, frame: frame);
}

/// Returns a 4-bit-per-pixel PVRTC texture for [image]. Use a square image
/// with power-of-two dimensions. Only one texture is written regardless of
/// [singleFrame].
///
/// An empty image throws an `ImageException`.
Uint8List encodePvr(Image image, {bool singleFrame = false}) =>
    PvrEncoder().encode(image, singleFrame: singleFrame);

/// Writes [image] to [path] as PVR using [encodePvr].
///
/// [singleFrame] has no effect on a single texture. Returns true on success or
/// false on the web. Encoding and file errors propagate.
Future<bool> encodePvrFile(String path, Image image,
    {bool singleFrame = false}) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = PvrEncoder().encode(image, singleFrame: singleFrame);
  return writeFile(path, bytes);
}
