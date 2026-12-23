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

/// Return the [Decoder] that can decode image with the given [name],
/// by looking at the file extension.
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

/// Return the [Encoder] that can decode image with the given [name],
/// by looking at the file extension.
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

/// Find the [ImageFormat] for the given file data.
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

/// Create a [Decoder] for the given [format] type.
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

/// Find a [Decoder] that is able to decode the given image [data].
/// Use this is you don't know the type of image it is.
/// **WARNING** Since this will check the image data against all known decoders,
/// it is much slower than using an explicit decoder.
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

/// Decode the given image file bytes by first identifying the format of the
/// file and using that decoder to decode the file into an [Image].
///
/// All of the frames of an animated image are decoded, each the size of the
/// whole image. To save memory and time when only one frame is needed, pass
/// its index as [frame].
///
/// **WARNING** Since this will check the image data against all known decoders,
/// it is much slower than using an explicit decoder.
Image? decodeImage(Uint8List data, {int? frame}) {
  final decoder = findDecoderForData(data);
  return decoder?.decode(data, frame: frame);
}

/// Decodes the given image file bytes, using the filename extension to
/// determine the decoder.
///
/// All of the frames of an animated image are decoded unless [frame] is given.
Image? decodeNamedImage(String path, Uint8List data, {int? frame}) {
  final decoder = findDecoderForNamedImage(path);
  if (decoder != null) {
    return decoder.decode(data, frame: frame);
  }
  return decodeImage(data, frame: frame);
}

/// Decode an image from a file path. For platforms that do not support dart:io,
/// such as the web, this will return null.
/// **WARNING** Since this will check the image data against all known decoders,
/// it is much slower than using an explicit decoder.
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

/// Encode the [image] to a file at the given [path]. The format of the image
/// file is determined from the extension of the file. If the image was
/// successfully written to the file, true will be returned, otherwise false.
/// For platforms that do not support dart:io, false will be returned.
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

/// Decode a JPG formatted image.
///
/// Images with more than [maxPixels] pixels (width * height) throw an
/// ImageException; if null, [Decoder.defaultMaxPixels] is used.
///
/// [scale] (1, 2, 4 or 8) decodes the image scaled down by that factor, which
/// is much faster and uses less memory: a quick way to make a thumbnail.
Image? decodeJpg(Uint8List bytes, {int? maxPixels, int scale = 1}) =>
    JpegDecoder(maxPixels: maxPixels, scale: scale).decode(bytes);

/// Decode a JPG formatted image from a file. If the platform does not support
/// dart:io, null will be returned.
Future<Image?> decodeJpgFile(String path,
    {int? maxPixels, int scale = 1}) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return JpegDecoder(maxPixels: maxPixels, scale: scale).decode(bytes);
}

/// Encode an [image] to the JPEG format.
Uint8List encodeJpg(
  Image image, {
  int quality = 100,
  JpegChroma chroma = JpegChroma.yuv444,
}) =>
    JpegEncoder(quality: quality).encode(image, chroma: chroma);

/// Encode an [image] to a JPG file at the given [path].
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

/// Decode a PNG formatted [Image].
Image? decodePng(Uint8List bytes, {int? frame}) =>
    PngDecoder().decode(bytes, frame: frame);

/// Decode a PNG formatted image from a file. If the platform does not support
/// dart:io, null will be returned.
Future<Image?> decodePngFile(String path) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return PngDecoder().decode(bytes);
}

/// Encode an image to the PNG format.
Uint8List encodePng(Image image,
        {bool singleFrame = false,
        int level = 6,
        PngFilter filter = PngFilter.paeth,
        PngCicpData? cicpData}) =>
    PngEncoder(filter: filter, level: level, cicpData: cicpData)
        .encode(image, singleFrame: singleFrame);

/// Encode an [image] to a PNG file at the given [path].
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

/// Decode a farbfeld formatted image.
Image? decodeFarbfeld(Uint8List bytes) => FarbfeldDecoder().decode(bytes);

/// Decode a farbfeld formatted image from a file. If the platform does not
/// support dart:io, null will be returned.
Future<Image?> decodeFarbfeldFile(String path) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return FarbfeldDecoder().decode(bytes);
}

/// Encode an image to the farbfeld format, which is always 16-bit RGBA.
Uint8List encodeFarbfeld(Image image) => FarbfeldEncoder().encode(image);

/// Encode an [image] to a farbfeld file at the given [path].
Future<bool> encodeFarbfeldFile(String path, Image image) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = FarbfeldEncoder().encode(image);
  return writeFile(path, bytes);
}

/// Decode a PNM formatted [Image].
Image? decodePnm(Uint8List bytes) => PnmDecoder().decode(bytes);

/// Decode a PNM formatted image from a file.
Future<Image?> decodePnmFile(String path) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return PnmDecoder().decode(bytes);
}

/// Decode a TGA formatted image.
Image? decodeTga(Uint8List bytes, {int? frame}) =>
    TgaDecoder().decode(bytes, frame: frame);

/// Decode a TGA formatted image from a file. If the platform does not support
/// dart:io, null will be returned.
Future<Image?> decodeTgaFile(String path) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return TgaDecoder().decode(bytes);
}

/// Encode an image to the TGA format.
Uint8List encodeTga(Image image) => TgaEncoder().encode(image);

/// Encode an [image] to a TGA file at the given [path].
Future<bool> encodeTgaFile(String path, Image image) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = TgaEncoder().encode(image);
  return writeFile(path, bytes);
}

/// Decode a WebP formatted image
Image? decodeWebP(Uint8List bytes, {int? frame}) =>
    WebPDecoder().decode(bytes, frame: frame);

/// Decode a WebP formatted image from a file. If the platform does not support
/// dart:io, null will be returned.
Future<Image?> decodeWebPFile(String path, {int? frame}) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return WebPDecoder().decode(bytes, frame: frame);
}

/// Encode an image to the WebP format.
///
/// **Lossless by default**, which reproduces the image exactly. Everything
/// below except [singleFrame] applies only to the lossy coding, so
/// `encodeWebP(image, quality: 40)` on its own does nothing at all: pass
/// `lossless: false` first.
///
/// ```dart
/// // Photographs and screenshots, where WebP replaces JPEG.
/// encodeWebP(image, lossless: false, quality: 75, method: 6);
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
/// large transparent areas
///
/// An image with more than one frame is written as an animation unless
/// [singleFrame] asks for just the first, and a frame larger than the canvas
/// is refused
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

/// Encode an [image] to a WebP file at the given [path].
///
/// The options are [encodeWebP]'s; note that it is lossless by default, so
/// [quality] and [method] do nothing without `lossless: false`.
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

/// Decode a GIF formatted image.
Image? decodeGif(Uint8List bytes, {int? frame}) =>
    GifDecoder().decode(bytes, frame: frame);

/// Decode a GIF formatted image from a file. If the platform does not support
/// dart:io, null will be returned.
Future<Image?> decodeGifFile(String path, {int? frame}) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return GifDecoder().decode(bytes, frame: frame);
}

/// Encode an image to the GIF format.
///
/// The [samplingFactor] specifies the sampling factor for
/// NeuQuant image quantization. It is responsible for reducing
/// the amount of unique colors in your images to 256.
/// A sampling factor of 10 gives you a reasonable trade-off between
/// image quality and quantization speed.
/// If you know that you have less than 256 colors in your frames
/// anyway, you should supply a very large [samplingFactor] for maximum
/// performance.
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

/// Encode an [image] to a GIF file at the given [path].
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

/// Decode a TIFF formatted image.
Image? decodeTiff(Uint8List bytes, {int? frame}) =>
    TiffDecoder().decode(bytes, frame: frame);

/// Decode a TIFF formatted image from a file. If the platform does not support
/// dart:io, null will be returned.
Future<Image?> decodeTiffFile(String path, {int? frame}) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return TiffDecoder().decode(bytes, frame: frame);
}

Uint8List encodeTiff(Image image, {bool singleFrame = false}) =>
    TiffEncoder().encode(image, singleFrame: singleFrame);

/// Encode an [image] to a TIFF file at the given [path].
Future<bool> encodeTiffFile(String path, Image image,
    {bool singleFrame = false}) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = TiffEncoder().encode(image, singleFrame: singleFrame);
  return writeFile(path, bytes);
}

/// Decode a Photoshop PSD formatted image.
Image? decodePsd(Uint8List bytes) => PsdDecoder().decode(bytes);

/// Decode a PSD formatted image from a file. If the platform does not support
/// dart:io, null will be returned.
Future<Image?> decodePsdFile(String path) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return PsdDecoder().decode(bytes);
}

/// Decode an OpenEXR formatted image. EXR is a high dynamic range format.
Image? decodeExr(Uint8List bytes) => ExrDecoder().decode(bytes);

/// Decode a EXR formatted image from a file. If the platform does not support
/// dart:io, null will be returned.
Future<Image?> decodeExrFile(String path) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return ExrDecoder().decode(bytes);
}

/// Decode a BMP formatted image.
Image? decodeBmp(Uint8List bytes) => BmpDecoder().decode(bytes);

/// Decode a BMP formatted image from a file. If the platform does not support
/// dart:io, null will be returned.
Future<Image?> decodeBmpFile(String path) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return BmpDecoder().decode(bytes);
}

/// Encode an [Image] to the BMP format.
Uint8List encodeBmp(Image image) => BmpEncoder().encode(image);

/// Encode an [image] to a TIFF file at the given [path].
Future<bool> encodeBmpFile(String path, Image image) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = BmpEncoder().encode(image);
  return writeFile(path, bytes);
}

/// Encode an [Image] to the CUR format.
Uint8List encodeCur(Image image, {bool singleFrame = false}) =>
    CurEncoder().encode(image, singleFrame: singleFrame);

/// Encode an [image] to a CUR file at the given [path].
Future<bool> encodeCurFile(String path, Image image,
    {bool singleFrame = false}) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = CurEncoder().encode(image, singleFrame: singleFrame);
  return writeFile(path, bytes);
}

/// Decode an ICO image.
Image? decodeIco(Uint8List bytes, {int? frame}) =>
    IcoDecoder().decode(bytes, frame: frame);

/// Decode a ICO formatted image from a file. If the platform does not support
/// dart:io, null will be returned.
Future<Image?> decodeIcoFile(String path, {int? frame}) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return IcoDecoder().decode(bytes, frame: frame);
}

/// Encode an image to the ICO format.
Uint8List encodeIco(Image image, {bool singleFrame = false}) =>
    IcoEncoder().encode(image, singleFrame: singleFrame);

/// Encode an [image] to a ICO file at the given [path].
Future<bool> encodeIcoFile(String path, Image image,
    {bool singleFrame = false}) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = IcoEncoder().encode(image, singleFrame: singleFrame);
  return writeFile(path, bytes);
}

/// Decode an PVR image.
Image? decodePvr(Uint8List bytes, {int? frame}) =>
    PvrDecoder().decode(bytes, frame: frame);

/// Decode a PVR formatted image from a file. If the platform does not support
/// dart:io, null will be returned.
Future<Image?> decodePvrFile(String path, {int? frame}) async {
  final bytes = await readFile(path);
  if (bytes == null) {
    return null;
  }
  return PvrDecoder().decode(bytes, frame: frame);
}

/// Encode an image to the PVR format.
Uint8List encodePvr(Image image, {bool singleFrame = false}) =>
    PvrEncoder().encode(image, singleFrame: singleFrame);

/// Encode an [image] to a PVR file at the given [path].
Future<bool> encodePvrFile(String path, Image image,
    {bool singleFrame = false}) async {
  if (!supportsFileAccess()) {
    return false;
  }
  final bytes = PvrEncoder().encode(image, singleFrame: singleFrame);
  return writeFile(path, bytes);
}
