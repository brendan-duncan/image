import 'dart:math';
import 'dart:typed_data';

import '../color/channel.dart';
import '../color/color.dart';
import '../color/format.dart';
import '../draw/blend_mode.dart';
import '../exif/exif_data.dart';
import '../filter/contrast.dart' show ContrastMode;
import '../filter/dither_image.dart';
import '../filter/noise.dart';
import '../filter/pixelate.dart';
import '../filter/quantize.dart';
import '../filter/separable_kernel.dart';
import '../font/bitmap_font.dart';
import '../formats/png_encoder.dart';
import '../image/icc_profile.dart';
import '../image/image.dart';
import '../image/interpolation.dart';
import '../image/palette.dart';
import '../transform/copy_expand_canvas.dart';
import '../transform/flip.dart';
import '../transform/trim.dart';
import '../util/_internal.dart';
import '../util/point.dart';
import '../util/quantizer.dart';
import 'draw/composite_image_cmd.dart';
import 'draw/draw_char_cmd.dart';
import 'draw/draw_circle_cmd.dart';
import 'draw/draw_line_cmd.dart';
import 'draw/draw_pixel_cmd.dart';
import 'draw/draw_polygon_cmd.dart';
import 'draw/draw_rect_cmd.dart';
import 'draw/draw_string_cmd.dart';
import 'draw/fill_circle_cmd.dart';
import 'draw/fill_cmd.dart';
import 'draw/fill_flood_cmd.dart';
import 'draw/fill_gradient_cmd.dart';
import 'draw/fill_polygon_cmd.dart';
import 'draw/fill_rect_cmd.dart';
import 'executor.dart';
import 'filter/adjust_color_cmd.dart';
import 'filter/barrel_distortion_cmd.dart';
import 'filter/billboard_cmd.dart';
import 'filter/bleach_bypass_cmd.dart';
import 'filter/bulge_distortion_cmd.dart';
import 'filter/bump_to_normal_cmd.dart';
import 'filter/chromatic_aberration_cmd.dart';
import 'filter/color_halftone_cmd.dart';
import 'filter/color_offset_cmd.dart';
import 'filter/contrast_cmd.dart';
import 'filter/convolution_cmd.dart';
import 'filter/copy_image_channels_cmd.dart';
import 'filter/dither_image_cmd.dart';
import 'filter/dot_screen_cmd.dart';
import 'filter/drop_shadow_cmd.dart';
import 'filter/edge_glow_cmd.dart';
import 'filter/emboss_cmd.dart';
import 'filter/filter_cmd.dart';
import 'filter/gamma_cmd.dart';
import 'filter/gaussian_blur_cmd.dart';
import 'filter/grayscale_cmd.dart';
import 'filter/hdr_to_ldr_cmd.dart';
import 'filter/hexagon_pixelate_cmd.dart';
import 'filter/invert_cmd.dart';
import 'filter/luminance_threshold_cmd.dart';
import 'filter/monochrome_cmd.dart';
import 'filter/noise_cmd.dart';
import 'filter/normalize_cmd.dart';
import 'filter/pixelate_cmd.dart';
import 'filter/quantize_cmd.dart';
import 'filter/reinhard_tonemap_cmd.dart';
import 'filter/remap_colors_cmd.dart';
import 'filter/scale_rgba_cmd.dart';
import 'filter/separable_convolution_cmd.dart';
import 'filter/sepia_cmd.dart';
import 'filter/sketch_cmd.dart';
import 'filter/smooth_cmd.dart';
import 'filter/sobel_cmd.dart';
import 'filter/stretch_distortion_cmd.dart';
import 'filter/vignette_cmd.dart';
import 'formats/bmp_cmd.dart';
import 'formats/cur_cmd.dart';
import 'formats/decode_image_cmd.dart';
import 'formats/decode_image_file_cmd.dart';
import 'formats/decode_named_image_cmd.dart';
import 'formats/exr_cmd.dart';
import 'formats/farbfeld_cmd.dart';
import 'formats/gif_cmd.dart';
import 'formats/ico_cmd.dart';
import 'formats/jpg_cmd.dart';
import 'formats/png_cmd.dart';
import 'formats/psd_cmd.dart';
import 'formats/pvr_cmd.dart';
import 'formats/tga_cmd.dart';
import 'formats/tiff_cmd.dart';
import 'formats/webp_cmd.dart';
import 'formats/write_to_file_cmd.dart';
import 'image/add_frames_cmd.dart';
import 'image/convert_cmd.dart';
import 'image/copy_image_cmd.dart';
import 'image/create_image_cmd.dart';
import 'image/image_cmd.dart';
import 'transform/bake_orientation_cmd.dart';
import 'transform/copy_crop_circle_cmd.dart';
import 'transform/copy_crop_cmd.dart';
import 'transform/copy_crop_squircle_cmd.dart';
import 'transform/copy_expand_canvas_cmd.dart';
import 'transform/copy_flip_cmd.dart';
import 'transform/copy_rectify_cmd.dart';
import 'transform/copy_resize_cmd.dart';
import 'transform/copy_resize_crop_square_cmd.dart';
import 'transform/copy_rotate_cmd.dart';
import 'transform/flip_cmd.dart';
import 'transform/trim_cmd.dart';

/// Records image operations and runs them in order on demand.
///
/// Use a cascade to build the pipeline. Each step uses the previous result.
/// Operations that take a mask accept a second [Command] producing the mask
/// image. Use [copy] before modifying an image you want to keep.
///
/// Await [execute] for local execution, [executeThread] for a background
/// isolate where supported, or a result method such as [getBytes]. File steps
/// require file system access. Use bytes on the web.
///
/// ```dart
/// final cmd = img.Command()
///   ..image(image)
///   ..copyResize(width: 120)
///   ..encodePng();
/// final png = await cmd.getBytesThread();
/// ```
class Command {
  /// The preceding step when this command is part of a pipeline.
  Command? input;

  /// First operation recorded in this pipeline, if any.
  Command? firstSubCommand;
  Command? _subCommand;

  /// Whether this step still needs to run. Use [setDirty] to rerun a chain.
  bool dirty = true;

  /// Output Image generated by the command.
  Image? outputImage;

  /// Output bytes generated by the command.
  Uint8List? outputBytes;

  /// Additional result supplied by a custom command, if any.
  Object? outputObject;

  /// Starts an empty pipeline or a step that depends on [input].
  Command([this.input]);

  // Image commands

  /// Uses the supplied [image] as the current image. Local operations can
  /// modify it. Call [copy] next to keep the original.
  void image(Image image) {
    subCommand = ImageCmd(subCommand, image);
  }

  /// Starts a blank [Image] of [width] by [height] pixels. Defaults to 8-bit
  /// RGB. Set [numChannels] to 4 for RGBA. [format] sets channel storage. Use
  /// [withPalette] and [paletteFormat] or supply a [palette] for indexed
  /// color. [exif], [iccp] and [textData] provide metadata.
  void createImage(
      {required int width,
      required int height,
      Format format = Format.uint8,
      int numChannels = 3,
      bool withPalette = false,
      Format paletteFormat = Format.uint8,
      Palette? palette,
      ExifData? exif,
      IccProfile? iccp,
      Map<String, String>? textData}) {
    subCommand = CreateImageCmd(subCommand,
        width: width,
        height: height,
        format: format,
        numChannels: numChannels,
        withPalette: withPalette,
        paletteFormat: paletteFormat,
        palette: palette,
        exif: exif,
        iccp: iccp,
        textData: textData);
  }

  /// Converts the current image with [Image.convert]. Set [format] for channel
  /// precision, [numChannels] for the new layout, [alpha] for added opacity
  /// and [withPalette] for indexed output.
  void convert(
      {int? numChannels,
      Format? format,
      num? alpha,
      bool withPalette = false}) {
    subCommand = ConvertCmd(subCommand,
        numChannels: numChannels,
        format: format,
        alpha: alpha,
        withPalette: withPalette);
  }

  /// Clones the current image and its frames so later changes leave the
  /// original intact.
  void copy() {
    subCommand = CopyImageCmd(subCommand);
  }

  /// Calls [callback] with indices from zero through [count] minus one.
  /// Appends each returned image, skipping null results.
  void addFrames(int count, AddFramesFunction callback) {
    subCommand = AddFramesCmd(subCommand, count, callback);
  }

  /// Calls [callback] once per frame and keeps each returned image. Equivalent
  /// to [filter].
  void forEachFrame(FilterFunction callback) {
    subCommand = FilterCmd(subCommand, callback);
  }

  // Formats Commands

  /// Detects the format of [data] and decodes the image, including animation
  /// frames. Use a format-specific step if the format is known.
  void decodeImage(Uint8List data) {
    subCommand = DecodeImageCmd(subCommand, data);
  }

  /// Decodes [data] using the extension of [path]. An unknown extension
  /// triggers format detection. No file is read.
  void decodeNamedImage(String path, Uint8List data) {
    subCommand = DecodeNamedImageCmd(subCommand, path, data);
  }

  /// Loads [path] using the extension first, then tries format detection if
  /// the extension is unknown or decoding returns null. On the web use
  /// [decodeImage] with bytes.
  void decodeImageFile(String path) {
    subCommand = DecodeImageFileCmd(subCommand, path);
  }

  /// Saves the current bytes to [path] unchanged. If only an image is
  /// available, the extension selects the encoder. Use an explicit encode step
  /// first for custom options. No file is written on the web or if the
  /// required encoder is unavailable.
  void writeToFile(String path) {
    subCommand = WriteToFileCmd(subCommand, path);
  }

  // Bmp

  /// Decodes BMP bytes from [data] as the current image.
  ///
  /// See the direct function
  /// [decodeBmp](https://pub.dev/documentation/image/latest/image/decodeBmp.html).
  void decodeBmp(Uint8List data) {
    subCommand = DecodeBmpCmd(subCommand, data);
  }

  /// Loads BMP from [path] when executed. Use [decodeBmp] with bytes on the
  /// web.
  ///
  /// See the direct function
  /// [decodeBmpFile](https://pub.dev/documentation/image/latest/image/decodeBmpFile.html).
  void decodeBmpFile(String path) {
    subCommand = DecodeBmpFileCmd(subCommand, path);
  }

  /// Encodes the current image as BMP bytes for [getBytes] or [writeToFile].
  ///
  /// See the direct function
  /// [encodeBmp](https://pub.dev/documentation/image/latest/image/encodeBmp.html).
  void encodeBmp() {
    subCommand = EncodeBmpCmd(subCommand);
  }

  /// Writes the current image to [path] as BMP. Use [encodeBmp] for bytes or
  /// web output.
  ///
  /// See the direct function
  /// [encodeBmpFile](https://pub.dev/documentation/image/latest/image/encodeBmpFile.html).
  void encodeBmpFile(String path) {
    subCommand = EncodeBmpFileCmd(subCommand, path);
  }

  // Cur

  /// Encodes the current image as CUR bytes for [getBytes] or [writeToFile].
  /// The hot spot is the top-left corner.
  ///
  /// See the direct function
  /// [encodeCur](https://pub.dev/documentation/image/latest/image/encodeCur.html).
  void encodeCur() {
    subCommand = EncodeCurCmd(subCommand);
  }

  /// Writes the current image to [path] as CUR. Use [encodeCur] for bytes or
  /// web output. The hot spot is the top-left corner.
  ///
  /// See the direct function
  /// [encodeCurFile](https://pub.dev/documentation/image/latest/image/encodeCurFile.html).
  void encodeCurFile(String path) {
    subCommand = EncodeCurFileCmd(subCommand, path);
  }

  // Exr

  /// Decodes OpenEXR bytes from [data] as the current image.
  ///
  /// See the direct function
  /// [decodeExr](https://pub.dev/documentation/image/latest/image/decodeExr.html).
  void decodeExr(Uint8List data) {
    subCommand = DecodeExrCmd(subCommand, data);
  }

  /// Loads OpenEXR from [path] when executed. Use [decodeExr] with bytes on
  /// the web.
  ///
  /// See the direct function
  /// [decodeExrFile](https://pub.dev/documentation/image/latest/image/decodeExrFile.html).
  void decodeExrFile(String path) {
    subCommand = DecodeExrFileCmd(subCommand, path);
  }

  // Farbfeld

  /// Decodes farbfeld bytes from [data] as the current image.
  ///
  /// See the direct function
  /// [decodeFarbfeld](https://pub.dev/documentation/image/latest/image/decodeFarbfeld.html).
  void decodeFarbfeld(Uint8List data) {
    subCommand = DecodeFarbfeldCmd(subCommand, data);
  }

  /// Loads farbfeld from [path] when executed. Use [decodeFarbfeld] with bytes
  /// on the web.
  ///
  /// See the direct function
  /// [decodeFarbfeldFile](https://pub.dev/documentation/image/latest/image/decodeFarbfeldFile.html).
  void decodeFarbfeldFile(String path) {
    subCommand = DecodeFarbfeldFileCmd(subCommand, path);
  }

  /// Encodes the current image as farbfeld bytes for [getBytes] or
  /// [writeToFile].
  ///
  /// See the direct function
  /// [encodeFarbfeld](https://pub.dev/documentation/image/latest/image/encodeFarbfeld.html).
  void encodeFarbfeld() {
    subCommand = EncodeFarbfeldCmd(subCommand);
  }

  /// Writes the current image to [path] as farbfeld. Use [encodeFarbfeld] for
  /// bytes or web output.
  ///
  /// See the direct function
  /// [encodeFarbfeldFile](https://pub.dev/documentation/image/latest/image/encodeFarbfeldFile.html).
  void encodeFarbfeldFile(String path) {
    subCommand = EncodeFarbfeldFileCmd(subCommand, path);
  }

  // Gif

  /// Decodes GIF bytes from [data] as the current image. Includes all
  /// animation frames.
  ///
  /// See the direct function
  /// [decodeGif](https://pub.dev/documentation/image/latest/image/decodeGif.html).
  void decodeGif(Uint8List data) {
    subCommand = DecodeGifCmd(subCommand, data);
  }

  /// Loads GIF from [path] when executed. Use [decodeGif] with bytes on the
  /// web. Includes all animation frames.
  ///
  /// See the direct function
  /// [decodeGifFile](https://pub.dev/documentation/image/latest/image/decodeGifFile.html).
  void decodeGifFile(String path) {
    subCommand = DecodeGifFileCmd(subCommand, path);
  }

  /// Encodes the current image as GIF bytes for [getBytes] or [writeToFile].
  /// [samplingFactor] sets the palette sampling interval. [dither] reduces
  /// color banding. [ditherScanOrder] overrides [ditherSerpentine].
  ///
  /// See the direct function
  /// [encodeGif](https://pub.dev/documentation/image/latest/image/encodeGif.html).
  void encodeGif({
    int samplingFactor = 10,
    DitherKernel dither = DitherKernel.floydSteinberg,
    // Use ditherScanOrder: DitherScanOrder.serpentine instead.
    bool ditherSerpentine = false,
    DitherScanOrder? ditherScanOrder,
  }) {
    subCommand = EncodeGifCmd(subCommand,
        samplingFactor: samplingFactor,
        dither: dither,
        ditherScanOrder: ditherScanOrder ??
            (ditherSerpentine
                ? DitherScanOrder.serpentine
                : DitherScanOrder.raster));
  }

  /// Writes the current image to [path] as GIF. Use [encodeGif] for bytes or
  /// web output. [samplingFactor] sets the palette sampling interval. [dither]
  /// reduces color banding. [ditherScanOrder] overrides [ditherSerpentine].
  ///
  /// See the direct function
  /// [encodeGifFile](https://pub.dev/documentation/image/latest/image/encodeGifFile.html).
  void encodeGifFile(
    String path, {
    int samplingFactor = 10,
    DitherKernel dither = DitherKernel.floydSteinberg,
    // Use ditherScanOrder: DitherScanOrder.serpentine instead.
    bool ditherSerpentine = false,
    DitherScanOrder? ditherScanOrder,
  }) {
    subCommand = EncodeGifFileCmd(subCommand, path,
        samplingFactor: samplingFactor,
        dither: dither,
        ditherScanOrder: ditherScanOrder ??
            (ditherSerpentine
                ? DitherScanOrder.serpentine
                : DitherScanOrder.raster));
  }

  // Ico

  /// Decodes ICO bytes from [data] as the current image. Each icon size
  /// becomes a frame.
  ///
  /// See the direct function
  /// [decodeIco](https://pub.dev/documentation/image/latest/image/decodeIco.html).
  void decodeIco(Uint8List data) {
    subCommand = DecodeIcoCmd(subCommand, data);
  }

  /// Loads ICO from [path] when executed. Use [decodeIco] with bytes on the
  /// web. Each icon size becomes a frame.
  ///
  /// See the direct function
  /// [decodeIcoFile](https://pub.dev/documentation/image/latest/image/decodeIcoFile.html).
  void decodeIcoFile(String path) {
    subCommand = DecodeIcoFileCmd(subCommand, path);
  }

  /// Encodes the current image as ICO bytes for [getBytes] or [writeToFile].
  /// Each frame must fit within 256 by 256 pixels.
  ///
  /// See the direct function
  /// [encodeIco](https://pub.dev/documentation/image/latest/image/encodeIco.html).
  void encodeIco() {
    subCommand = EncodeIcoCmd(subCommand);
  }

  /// Writes the current image to [path] as ICO. Use [encodeIco] for bytes or
  /// web output. Each frame must fit within 256 by 256 pixels.
  ///
  /// See the direct function
  /// [encodeIcoFile](https://pub.dev/documentation/image/latest/image/encodeIcoFile.html).
  void encodeIcoFile(String path) {
    subCommand = EncodeIcoFileCmd(subCommand, path);
  }

  // Jpeg

  /// Decodes JPEG bytes from [data] as the current image. Set [scale] to 1, 2,
  /// 4 or 8. [maxPixels] limits the original pixel count.
  ///
  /// See the direct function
  /// [decodeJpg](https://pub.dev/documentation/image/latest/image/decodeJpg.html).
  void decodeJpg(Uint8List data, {int scale = 1, int? maxPixels}) {
    subCommand =
        DecodeJpgCmd(subCommand, data, scale: scale, maxPixels: maxPixels);
  }

  /// Loads JPEG from [path] when executed. Use [decodeJpg] with bytes on the
  /// web. Use [decodeJpg] for reduced resolution.
  ///
  /// See the direct function
  /// [decodeJpgFile](https://pub.dev/documentation/image/latest/image/decodeJpgFile.html).
  void decodeJpgFile(String path) {
    subCommand = DecodeJpgFileCmd(subCommand, path);
  }

  /// Encodes the current image as JPEG bytes for [getBytes] or [writeToFile].
  /// [quality] ranges from 1 to 100. Try 85 for photos.
  ///
  /// See the direct function
  /// [encodeJpg](https://pub.dev/documentation/image/latest/image/encodeJpg.html).
  void encodeJpg({int quality = 100}) {
    subCommand = EncodeJpgCmd(subCommand, quality: quality);
  }

  /// Writes the current image to [path] as JPEG. Use [encodeJpg] for bytes or
  /// web output. [quality] ranges from 1 to 100. Try 85 for photos.
  ///
  /// See the direct function
  /// [encodeJpgFile](https://pub.dev/documentation/image/latest/image/encodeJpgFile.html).
  void encodeJpgFile(String path, {int quality = 100}) {
    subCommand = EncodeJpgFileCmd(subCommand, path, quality: quality);
  }

  // Png

  /// Decodes PNG bytes from [data] as the current image. Includes all
  /// animation frames.
  ///
  /// See the direct function
  /// [decodePng](https://pub.dev/documentation/image/latest/image/decodePng.html).
  void decodePng(Uint8List data) {
    subCommand = DecodePngCmd(subCommand, data);
  }

  /// Loads PNG from [path] when executed. Use [decodePng] with bytes on the
  /// web. Includes all animation frames.
  ///
  /// See the direct function
  /// [decodePngFile](https://pub.dev/documentation/image/latest/image/decodePngFile.html).
  void decodePngFile(String path) {
    subCommand = DecodePngFileCmd(subCommand, path);
  }

  /// Encodes the current image as PNG bytes for [getBytes] or [writeToFile].
  /// [level] (0 to 9) and [filter] adjust lossless compression.
  ///
  /// See the direct function
  /// [encodePng](https://pub.dev/documentation/image/latest/image/encodePng.html).
  void encodePng({int level = 6, PngFilter filter = PngFilter.paeth}) {
    subCommand = EncodePngCmd(subCommand, level: level, filter: filter);
  }

  /// Writes the current image to [path] as PNG. Use [encodePng] for bytes or
  /// web output. [level] (0 to 9) and [filter] adjust lossless compression.
  ///
  /// See the direct function
  /// [encodePngFile](https://pub.dev/documentation/image/latest/image/encodePngFile.html).
  void encodePngFile(String path,
      {int level = 6, PngFilter filter = PngFilter.paeth}) {
    subCommand =
        EncodePngFileCmd(subCommand, path, level: level, filter: filter);
  }

  // Psd

  /// Decodes Photoshop PSD bytes from [data] as the current image.
  ///
  /// See the direct function
  /// [decodePsd](https://pub.dev/documentation/image/latest/image/decodePsd.html).
  void decodePsd(Uint8List data) {
    subCommand = DecodePsdCmd(subCommand, data);
  }

  /// Loads Photoshop PSD from [path] when executed. Use [decodePsd] with bytes
  /// on the web.
  ///
  /// See the direct function
  /// [decodePsdFile](https://pub.dev/documentation/image/latest/image/decodePsdFile.html).
  void decodePsdFile(String path) {
    subCommand = DecodePsdFileCmd(subCommand, path);
  }

  // Pvr

  /// Decodes PVR bytes from [data] as the current image.
  ///
  /// See the direct function
  /// [decodePvr](https://pub.dev/documentation/image/latest/image/decodePvr.html).
  void decodePvr(Uint8List data) {
    subCommand = DecodePvrCmd(subCommand, data);
  }

  /// Loads PVR from [path] when executed. Use [decodePvr] with bytes on the
  /// web.
  ///
  /// See the direct function
  /// [decodePvrFile](https://pub.dev/documentation/image/latest/image/decodePvrFile.html).
  void decodePvrFile(String path) {
    subCommand = DecodePvrFileCmd(subCommand, path);
  }

  /// Encodes the current image as PVR bytes for [getBytes] or [writeToFile].
  /// Use a square power-of-two texture.
  ///
  /// See the direct function
  /// [encodePvr](https://pub.dev/documentation/image/latest/image/encodePvr.html).
  void encodePvr() {
    subCommand = EncodePvrCmd(subCommand);
  }

  /// Writes the current image to [path] as PVR. Use [encodePvr] for bytes or
  /// web output. Use a square power-of-two texture.
  ///
  /// See the direct function
  /// [encodePvrFile](https://pub.dev/documentation/image/latest/image/encodePvrFile.html).
  void encodePvrFile(String path) {
    subCommand = EncodePvrFileCmd(subCommand, path);
  }

  // Tga

  /// Decodes TGA bytes from [data] as the current image.
  ///
  /// See the direct function
  /// [decodeTga](https://pub.dev/documentation/image/latest/image/decodeTga.html).
  void decodeTga(Uint8List data) {
    subCommand = DecodeTgaCmd(subCommand, data);
  }

  /// Loads TGA from [path] when executed. Use [decodeTga] with bytes on the
  /// web.
  ///
  /// See the direct function
  /// [decodeTgaFile](https://pub.dev/documentation/image/latest/image/decodeTgaFile.html).
  void decodeTgaFile(String path) {
    subCommand = DecodeTgaFileCmd(subCommand, path);
  }

  /// Encodes the current image as TGA bytes for [getBytes] or [writeToFile].
  ///
  /// See the direct function
  /// [encodeTga](https://pub.dev/documentation/image/latest/image/encodeTga.html).
  void encodeTga() {
    subCommand = EncodeTgaCmd(subCommand);
  }

  /// Writes the current image to [path] as TGA. Use [encodeTga] for bytes or
  /// web output.
  ///
  /// See the direct function
  /// [encodeTgaFile](https://pub.dev/documentation/image/latest/image/encodeTgaFile.html).
  void encodeTgaFile(String path) {
    subCommand = EncodeTgaFileCmd(subCommand, path);
  }

  // Tiff

  /// Decodes TIFF bytes from [data] as the current image. Each page becomes a
  /// frame.
  ///
  /// See the direct function
  /// [decodeTiff](https://pub.dev/documentation/image/latest/image/decodeTiff.html).
  void decodeTiff(Uint8List data) {
    subCommand = DecodeTiffCmd(subCommand, data);
  }

  /// Loads TIFF from [path] when executed. Use [decodeTiff] with bytes on the
  /// web. Each page becomes a frame.
  ///
  /// See the direct function
  /// [decodeTiffFile](https://pub.dev/documentation/image/latest/image/decodeTiffFile.html).
  void decodeTiffFile(String path) {
    subCommand = DecodeTiffFileCmd(subCommand, path);
  }

  /// Encodes the current image as TIFF bytes for [getBytes] or [writeToFile].
  /// Writes one uncompressed page per frame.
  ///
  /// See the direct function
  /// [encodeTiff](https://pub.dev/documentation/image/latest/image/encodeTiff.html).
  void encodeTiff() {
    subCommand = EncodeTiffCmd(subCommand);
  }

  /// Writes the current image to [path] as TIFF. Use [encodeTiff] for bytes or
  /// web output. Writes one uncompressed page per frame.
  ///
  /// See the direct function
  /// [encodeTiffFile](https://pub.dev/documentation/image/latest/image/encodeTiffFile.html).
  void encodeTiffFile(String path) {
    subCommand = EncodeTiffFileCmd(subCommand, path);
  }

  // WebP

  /// Decodes WebP bytes from [data] as the current image. Includes all
  /// animation frames.
  ///
  /// See the direct function
  /// [decodeWebP](https://pub.dev/documentation/image/latest/image/decodeWebP.html).
  void decodeWebP(Uint8List data) {
    subCommand = DecodeWebPCmd(subCommand, data);
  }

  /// Loads WebP from [path] when executed. Use [decodeWebP] with bytes on the
  /// web. Includes all animation frames.
  ///
  /// See the direct function
  /// [decodeWebPFile](https://pub.dev/documentation/image/latest/image/decodeWebPFile.html).
  void decodeWebPFile(String path) {
    subCommand = DecodeWebPFileCmd(subCommand, path);
  }

  /// Encodes the current image as WebP bytes for [getBytes] or [writeToFile].
  /// Uses lossless compression.
  ///
  /// See the direct function
  /// [encodeWebP](https://pub.dev/documentation/image/latest/image/encodeWebP.html).
  void encodeWebP() {
    subCommand = EncodeWebPCmd(subCommand);
  }

  /// Writes the current image to [path] as WebP. Use [encodeWebP] for bytes or
  /// web output. Uses lossless compression.
  ///
  /// See the direct function
  /// [encodeWebPFile](https://pub.dev/documentation/image/latest/image/encodeWebPFile.html).
  void encodeWebPFile(String path) {
    subCommand = EncodeWebPFileCmd(subCommand, path);
  }

  // Draw Commands

  /// Draws the first character of [char] at ([x], [y]) using [font],
  /// optionally tinted with [color]. [mask] supplies an image whose
  /// [maskChannel] controls local strength.
  /// [blend] selects how the new color combines with the underlying pixel.
  /// [linearBlend] mixes sRGB colors in linear light.
  ///
  /// See the direct function
  /// [drawChar](https://pub.dev/documentation/image/latest/image/drawChar.html).
  void drawChar(String char,
      {required BitmapFont font,
      required int x,
      required int y,
      Color? color,
      BlendMode blend = BlendMode.alpha,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = DrawCharCmd(subCommand, char,
        font: font,
        x: x,
        y: y,
        color: color,
        blend: blend,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Outlines a circle centered at ([x], [y]) with [radius] pixels in [color].
  /// Enable [antialias] to smooth its edge. [mask] supplies an image whose
  /// [maskChannel] controls local strength.
  /// [blend] selects how the new color combines with the underlying pixel.
  /// [linearBlend] mixes sRGB colors in linear light.
  ///
  /// See the direct function
  /// [drawCircle](https://pub.dev/documentation/image/latest/image/drawCircle.html).
  void drawCircle(
      {required int x,
      required int y,
      required int radius,
      required Color color,
      bool antialias = false,
      BlendMode blend = BlendMode.alpha,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = DrawCircleCmd(subCommand,
        x: x,
        y: y,
        radius: radius,
        color: color,
        antialias: antialias,
        blend: blend,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Draws the source rectangle at ([srcX], [srcY]) with size [srcW] by [srcH]
  /// into the rectangle at ([dstX], [dstY]) with size [dstW] by [dstH]. [src]
  /// supplies the overlay image. [center] centers it on the current image.
  /// [mask] supplies an image whose [maskChannel] controls local strength.
  /// [blend] selects how the new color combines with the underlying pixel.
  /// [linearBlend] mixes sRGB colors in linear light.
  ///
  /// See the direct function
  /// [compositeImage](https://pub.dev/documentation/image/latest/image/compositeImage.html).
  void compositeImage(Command? src,
      {int? dstX,
      int? dstY,
      int? dstW,
      int? dstH,
      int? srcX,
      int? srcY,
      int? srcW,
      int? srcH,
      BlendMode blend = BlendMode.alpha,
      bool linearBlend = false,
      bool center = false,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = CompositeImageCmd(subCommand, src,
        dstX: dstX,
        dstY: dstY,
        dstW: dstW,
        dstH: dstH,
        srcX: srcX,
        srcY: srcY,
        srcW: srcW,
        srcH: srcH,
        blend: blend,
        linearBlend: linearBlend,
        center: center,
        mask: mask,
        maskChannel: maskChannel);
  }

  /// Draws a line in [color] from ([x1], [y1]) to ([x2], [y2]). [thickness] is
  /// in pixels. Enable [antialias] for smoother edges. [mask] supplies an
  /// image whose [maskChannel] controls local strength.
  /// [blend] selects how the new color combines with the underlying pixel.
  /// [linearBlend] mixes sRGB colors in linear light.
  ///
  /// See the direct function
  /// [drawLine](https://pub.dev/documentation/image/latest/image/drawLine.html).
  void drawLine(
      {required int x1,
      required int y1,
      required int x2,
      required int y2,
      required Color color,
      bool antialias = false,
      num thickness = 1,
      BlendMode blend = BlendMode.alpha,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = DrawLineCmd(subCommand,
        x1: x1,
        y1: y1,
        x2: x2,
        y2: y2,
        color: color,
        antialias: antialias,
        thickness: thickness,
        blend: blend,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Draws at ([x], [y]). [filter] multiplies the color channels and [alpha]
  /// overrides opacity on a scale of 0 to 1. [color] supplies the pixel.
  /// [mask] supplies an image whose [maskChannel] controls local strength.
  /// [blend] selects how the new color combines with the underlying pixel.
  /// [linearBlend] mixes sRGB colors in linear light.
  ///
  /// See the direct function
  /// [drawPixel](https://pub.dev/documentation/image/latest/image/drawPixel.html).
  void drawPixel(int x, int y, Color color,
      {Color? filter,
      num? alpha,
      BlendMode blend = BlendMode.alpha,
      bool linearBlend = false,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = DrawPixelCmd(subCommand, x, y, color,
        filter: filter,
        alpha: alpha?.toDouble(),
        blend: blend,
        linearBlend: linearBlend,
        mask: mask,
        maskChannel: maskChannel);
  }

  /// Outlines the closed path through [vertices] in [color]. Use [thickness]
  /// for the line width in pixels and [antialias] for smoother edges. [mask]
  /// supplies an image whose [maskChannel] controls local strength.
  /// [blend] selects how the new color combines with the underlying pixel.
  /// [linearBlend] mixes sRGB colors in linear light.
  ///
  /// See the direct function
  /// [drawPolygon](https://pub.dev/documentation/image/latest/image/drawPolygon.html).
  void drawPolygon(
      {required List<Point> vertices,
      required Color color,
      bool antialias = false,
      num thickness = 1,
      BlendMode blend = BlendMode.alpha,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = DrawPolygonCmd(subCommand,
        vertices: vertices,
        color: color,
        antialias: antialias,
        thickness: thickness,
        blend: blend,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Outlines a rectangle between ([x1], [y1]) and ([x2], [y2]) in [color].
  /// [thickness] and the corner [radius] are in pixels. [mask] supplies an
  /// image whose [maskChannel] controls local strength.
  /// [blend] selects how the new color combines with the underlying pixel.
  /// [linearBlend] mixes sRGB colors in linear light.
  ///
  /// See the direct function
  /// [drawRect](https://pub.dev/documentation/image/latest/image/drawRect.html).
  void drawRect(
      {required int x1,
      required int y1,
      required int x2,
      required int y2,
      required Color color,
      num radius = 0,
      num thickness = 1,
      BlendMode blend = BlendMode.alpha,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = DrawRectCmd(subCommand,
        x1: x1,
        y1: y1,
        x2: x2,
        y2: y2,
        color: color,
        radius: radius,
        thickness: thickness,
        blend: blend,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Draws [string] with [font], tinted by [color]. Omit [x] or [y] to center
  /// along that axis. [rightJustify] makes [x] the right edge. Enable [wrap]
  /// to break long lines at word boundaries. [mask] supplies an image whose
  /// [maskChannel] controls local strength.
  /// [blend] selects how the new color combines with the underlying pixel.
  /// [linearBlend] mixes sRGB colors in linear light.
  ///
  /// See the direct function
  /// [drawString](https://pub.dev/documentation/image/latest/image/drawString.html).
  void drawString(String string,
      {required BitmapFont font,
      int? x,
      int? y,
      Color? color,
      bool wrap = false,
      bool rightJustify = false,
      BlendMode blend = BlendMode.alpha,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = DrawStringCmd(subCommand, string,
        font: font,
        x: x,
        y: y,
        color: color,
        wrap: wrap,
        rightJustify: rightJustify,
        blend: blend,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Replaces pixels with [color], including its alpha. [mask] supplies an
  /// image whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [fill](https://pub.dev/documentation/image/latest/image/fill.html).
  void fill(
      {required Color color,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand =
        FillCmd(subCommand, color: color, mask: mask, maskChannel: maskChannel);
  }

  /// Fills a circle centered at ([x], [y]) with [color]. [radius] is in
  /// pixels. Enable [antialias] to smooth its edge. [mask] supplies an image
  /// whose [maskChannel] controls local strength.
  /// [blend] selects how the new color combines with the underlying pixel.
  /// [linearBlend] mixes sRGB colors in linear light.
  ///
  /// See the direct function
  /// [fillCircle](https://pub.dev/documentation/image/latest/image/fillCircle.html).
  void fillCircle(
      {required int x,
      required int y,
      required int radius,
      required Color color,
      bool antialias = false,
      BlendMode blend = BlendMode.alpha,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = FillCircleCmd(subCommand,
        x: x,
        y: y,
        radius: radius,
        color: color,
        antialias: antialias,
        blend: blend,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Fills the connected region around ([x], [y]) with [color]. Only
  /// horizontal and vertical neighbors connect. An out-of-bounds starting
  /// point or fully transparent color leaves the image unchanged. [mask]
  /// supplies an image whose [maskChannel] controls local strength.
  /// [threshold] permits neighboring colors within a Lab distance.
  /// [compareAlpha] includes opacity in that test.
  ///
  /// See the direct function
  /// [fillFlood](https://pub.dev/documentation/image/latest/image/fillFlood.html).
  void fillFlood(
      {required int x,
      required int y,
      required Color color,
      num threshold = 0.0,
      bool compareAlpha = false,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = FillFloodCmd(subCommand,
        x: x,
        y: y,
        color: color,
        threshold: threshold,
        compareAlpha: compareAlpha,
        mask: mask,
        maskChannel: maskChannel);
  }

  /// Fills with [colors] along the line from ([x1], [y1]) to ([x2], [y2]). Use
  /// [stops] to position the colors. [mask] supplies an image whose
  /// [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [fillLinearGradient](https://pub.dev/documentation/image/latest/image/fillLinearGradient.html).
  void fillLinearGradient(
      {required num x1,
      required num y1,
      required num x2,
      required num y2,
      required List<Color> colors,
      List<num>? stops,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = FillLinearGradientCmd(subCommand,
        x1: x1,
        y1: y1,
        x2: x2,
        y2: y2,
        colors: colors,
        stops: stops,
        mask: mask,
        maskChannel: maskChannel);
  }

  /// Fills the interior of the closed path through [vertices] with [color].
  /// [mask] supplies an image whose [maskChannel] controls local strength.
  /// [blend] selects how the new color combines with the underlying pixel.
  /// [linearBlend] mixes sRGB colors in linear light.
  ///
  /// See the direct function
  /// [fillPolygon](https://pub.dev/documentation/image/latest/image/fillPolygon.html).
  void fillPolygon(
      {required List<Point> vertices,
      required Color color,
      BlendMode blend = BlendMode.alpha,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = FillPolygonCmd(subCommand,
        vertices: vertices,
        color: color,
        blend: blend,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Fills with [colors] radiating from ([x], [y]) to [radius] pixels. Use
  /// [stops] to position the colors. [mask] supplies an image whose
  /// [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [fillRadialGradient](https://pub.dev/documentation/image/latest/image/fillRadialGradient.html).
  void fillRadialGradient(
      {required num x,
      required num y,
      required num radius,
      required List<Color> colors,
      List<num>? stops,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = FillRadialGradientCmd(subCommand,
        x: x,
        y: y,
        radius: radius,
        colors: colors,
        stops: stops,
        mask: mask,
        maskChannel: maskChannel);
  }

  /// Fills the rectangle from ([x1], [y1]) to ([x2], [y2]) with [color]. Use
  /// [radius] for rounded corners. For square corners disabling [alphaBlend]
  /// replaces pixels directly, bypassing the mask. [mask] supplies an image
  /// whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [fillRect](https://pub.dev/documentation/image/latest/image/fillRect.html).
  void fillRect(
      {required int x1,
      required int y1,
      required int x2,
      required int y2,
      required Color color,
      num radius = 0,
      bool alphaBlend = true,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = FillRectCmd(subCommand,
        x1: x1,
        y1: y1,
        x2: x2,
        y2: y2,
        color: color,
        radius: radius,
        alphaBlend: alphaBlend,
        mask: mask,
        maskChannel: maskChannel);
  }

  // Filter Commands

  /// Adjusts color balance, brightness, contrast and saturation. [amount] sets
  /// the strength from 0 to 1. [mask] supplies an image whose [maskChannel]
  /// controls local strength.
  /// [blacks], [mids] and [whites] set color levels. [contrast], [saturation],
  /// [brightness] and [gamma] are neutral at 1. [exposure] increases
  /// brightness in stops and [hue] rotates colors in degrees. [temperature]
  /// and [tint] shift white balance from -1 to 1.
  ///
  /// See the direct function
  /// [adjustColor](https://pub.dev/documentation/image/latest/image/adjustColor.html).
  void adjustColor(
      {Color? blacks,
      Color? whites,
      Color? mids,
      num? contrast,
      num? saturation,
      num? brightness,
      num? gamma,
      num? exposure,
      num? hue,
      num? temperature,
      num? tint,
      num amount = 1,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = AdjustColorCmd(subCommand,
        blacks: blacks,
        whites: whites,
        mids: mids,
        contrast: contrast,
        saturation: saturation,
        brightness: brightness,
        gamma: gamma,
        exposure: exposure,
        hue: hue,
        temperature: temperature,
        tint: tint,
        amount: amount,
        mask: mask,
        maskChannel: maskChannel);
  }

  /// Bends straight edges or corrects lens distortion with [k1] and [k2].
  /// [mask] supplies an image whose [maskChannel] controls local strength.
  /// [zoom] magnifies the result around ([centerX], [centerY]).
  /// [interpolation] controls sampling between pixels. [linearBlend] mixes
  /// sRGB in linear light when interpolating.
  ///
  /// See the direct function
  /// [barrelDistortion](https://pub.dev/documentation/image/latest/image/barrelDistortion.html).
  void barrelDistortion(
      {num k1 = 0.2,
      num k2 = 0,
      num zoom = 1,
      num? centerX,
      num? centerY,
      Interpolation interpolation = Interpolation.nearest,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = BarrelDistortionCmd(subCommand,
        k1: k1,
        k2: k2,
        zoom: zoom,
        centerX: centerX,
        centerY: centerY,
        interpolation: interpolation,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Simulates an illuminated sign with a regular pattern of dots. Use a
  /// positive [grid] spacing in pixels. Larger values show fewer dots.
  /// [amount] sets the strength from 0 to 1. [mask] supplies an image whose
  /// [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [billboard](https://pub.dev/documentation/image/latest/image/billboard.html).
  void billboard(
      {num grid = 10,
      num amount = 1,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = BillboardCmd(subCommand,
        grid: grid, amount: amount, mask: mask, maskChannel: maskChannel);
  }

  /// Gives colors a high-contrast, muted film look by blending each pixel with
  /// its brightness. [amount] sets the strength from 0 to 1. [mask] supplies
  /// an image whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [bleachBypass](https://pub.dev/documentation/image/latest/image/bleachBypass.html).
  void bleachBypass(
      {num amount = 1,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = BleachBypassCmd(subCommand,
        amount: amount, mask: mask, maskChannel: maskChannel);
  }

  /// Magnifies or pinches a circular region around ([centerX], [centerY]). A
  /// positive [scale] bulges the center outward and a negative value pinches
  /// it. [radius] defaults to half the shorter side in pixels. [mask] supplies
  /// an image whose [maskChannel] controls local strength.
  /// [interpolation] controls sampling between pixels. [linearBlend] mixes
  /// sRGB in linear light when interpolating.
  ///
  /// See the direct function
  /// [bulgeDistortion](https://pub.dev/documentation/image/latest/image/bulgeDistortion.html).
  void bulgeDistortion(
      {int? centerX,
      int? centerY,
      num? radius,
      num scale = 0.5,
      Interpolation interpolation = Interpolation.nearest,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = BulgeDistortionCmd(subCommand,
        centerX: centerX,
        centerY: centerY,
        radius: radius,
        scale: scale,
        interpolation: interpolation,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Creates a new normal map from the red channel of every frame. Brighter
  /// red means greater height. Increase [strength] to exaggerate slopes. The
  /// original remains unchanged.
  ///
  /// See the direct function
  /// [bumpToNormal](https://pub.dev/documentation/image/latest/image/bumpToNormal.html).
  void bumpToNormal({num strength = 2}) {
    subCommand = BumpToNormalCmd(subCommand, strength: strength);
  }

  /// Creates red and blue fringes along edges. Each pixel takes red from
  /// [shift] pixels to its right and blue from the same distance to its left.
  /// Negative values reverse the effect. Green and alpha stay unchanged.
  /// [mask] supplies an image whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [chromaticAberration](https://pub.dev/documentation/image/latest/image/chromaticAberration.html).
  void chromaticAberration(
      {int shift = 5, Command? mask, Channel maskChannel = Channel.luminance}) {
    subCommand = ChromaticAberrationCmd(subCommand,
        shift: shift, mask: mask, maskChannel: maskChannel);
  }

  /// Simulates color printing with overlapping dot patterns. [angle] rotates
  /// the pattern in degrees around ([centerX], [centerY]). Increase the
  /// positive [size] for coarser dots. [amount] sets the strength from 0 to 1.
  /// [mask] supplies an image whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [colorHalftone](https://pub.dev/documentation/image/latest/image/colorHalftone.html).
  void colorHalftone(
      {num amount = 1,
      int? centerX,
      int? centerY,
      num angle = 180,
      num size = 5,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = ColorHalftoneCmd(subCommand,
        amount: amount,
        centerX: centerX,
        centerY: centerY,
        angle: angle,
        size: size,
        mask: mask,
        maskChannel: maskChannel);
  }

  /// Adds [red], [green], [blue] and [alpha] offsets in 8-bit units, scaled to
  /// the image bit depth. [mask] supplies an image whose [maskChannel]
  /// controls local strength.
  ///
  /// See the direct function
  /// [colorOffset](https://pub.dev/documentation/image/latest/image/colorOffset.html).
  void colorOffset(
      {num red = 0,
      num green = 0,
      num blue = 0,
      num alpha = 0,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = ColorOffsetCmd(subCommand,
        red: red,
        green: green,
        blue: blue,
        alpha: alpha,
        mask: mask,
        maskChannel: maskChannel);
  }

  /// Changes the separation of dark and light tones. [contrast] of 100 keeps
  /// the original, 80 softens it and 120 increases contrast. [mode] selects
  /// proportional scaling or an S-shaped curve. [mask] supplies an image whose
  /// [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [contrast](https://pub.dev/documentation/image/latest/image/contrast.html).
  void contrast(
      {required num contrast,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      ContrastMode mode = ContrastMode.proportional}) {
    subCommand = ContrastCmd(subCommand,
        contrast: contrast, mask: mask, maskChannel: maskChannel, mode: mode);
  }

  /// Combines each pixel with its eight neighbors using the nine weights in
  /// [filter], in row order. Divides the RGB sums by a nonzero [div], then
  /// adds [offset]. Use a divisor equal to the sum of the weights for a
  /// brightness-preserving blur. [amount] sets the strength from 0 to 1.
  /// [mask] supplies an image whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [convolution](https://pub.dev/documentation/image/latest/image/convolution.html).
  void convolution(
      {required List<num> filter,
      num div = 1.0,
      num offset = 0,
      num amount = 1,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = ConvolutionCmd(subCommand,
        filter: filter,
        div: div,
        offset: offset,
        amount: amount,
        mask: mask,
        maskChannel: maskChannel);
  }

  /// Copies selected channels from [from] into the current image. [red],
  /// [green], [blue] and [alpha] select the source for each output channel.
  /// Omitted channels keep their values. Enable [scaled] for nearest-neighbor
  /// scaling, otherwise [from] must cover the destination. [mask] supplies an
  /// image whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [copyImageChannels](https://pub.dev/documentation/image/latest/image/copyImageChannels.html).
  void copyImageChannels(
      {required Command? from,
      bool scaled = false,
      Channel? red,
      Channel? green,
      Channel? blue,
      Channel? alpha,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = CopyImageChannelsCmd(subCommand,
        from: from,
        scaled: scaled,
        red: red,
        green: green,
        blue: blue,
        alpha: alpha,
        mask: mask,
        maskChannel: maskChannel);
  }

  /// Maps colors to a palette while distributing rounding error to reduce
  /// visible bands. [quantizer] supplies the palette. [kernel] selects the
  /// algorithm. [scanOrder] defaults to zigzag and [serpentine] overrides it.
  /// [strength] scales Bayer patterns.
  ///
  /// See the direct function
  /// [ditherImage](https://pub.dev/documentation/image/latest/image/ditherImage.html).
  void ditherImage({
    Quantizer? quantizer,
    DitherKernel kernel = DitherKernel.floydSteinberg,
    // Use scanOrder: DitherScanOrder.serpentine instead.
    bool serpentine = false,
    DitherScanOrder? scanOrder,
    double strength = 1.0,
  }) {
    subCommand = DitherImageCmd(subCommand,
        quantizer: quantizer,
        kernel: kernel,
        serpentine: serpentine,
        scanOrder: scanOrder,
        strength: strength);
  }

  /// Creates a monochrome dot pattern. [angle] rotates it in degrees around
  /// ([centerX], [centerY]). Higher [size] values make the pattern repeat more
  /// often. [amount] sets the strength from 0 to 1. [mask] supplies an image
  /// whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [dotScreen](https://pub.dev/documentation/image/latest/image/dotScreen.html).
  void dotScreen(
      {num angle = 180,
      num size = 5.75,
      int? centerX,
      int? centerY,
      num amount = 1,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = DotScreenCmd(subCommand,
        angle: angle,
        size: size,
        centerX: centerX,
        centerY: centerY,
        amount: amount,
        mask: mask,
        maskChannel: maskChannel);
  }

  /// Produces a new RGBA image with a shadow behind the first frame. Positive
  /// [hShadow] and [vShadow] move the shadow right and down in pixels. [blur]
  /// sets the soft edge radius, with negative values treated as zero.
  /// [shadowColor] defaults to half-transparent black.
  ///
  /// See the direct function
  /// [dropShadow](https://pub.dev/documentation/image/latest/image/dropShadow.html).
  void dropShadow(int hShadow, int vShadow, int blur, {Color? shadowColor}) {
    subCommand = DropShadowCmd(subCommand, hShadow, vShadow, blur,
        shadowColor: shadowColor);
  }

  /// Adds a bright halo to edges where neighboring pixels differ in
  /// brightness. [amount] sets the strength from 0 to 1. [mask] supplies an
  /// image whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [edgeGlow](https://pub.dev/documentation/image/latest/image/edgeGlow.html).
  void edgeGlow(
      {num amount = 1,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = EdgeGlowCmd(subCommand,
        amount: amount, mask: mask, maskChannel: maskChannel);
  }

  /// Makes edges look raised by shading opposite sides of changes in
  /// brightness. [amount] sets the strength from 0 to 1. [mask] supplies an
  /// image whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [emboss](https://pub.dev/documentation/image/latest/image/emboss.html).
  void emboss(
      {num amount = 1,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = EmbossCmd(subCommand,
        amount: amount, mask: mask, maskChannel: maskChannel);
  }

  /// Adjusts midtone brightness by raising each normalized RGB channel to the
  /// power [gamma]. Try 0.8 to brighten or 1.2 to darken. A value of 1
  /// preserves brightness. Alpha is unchanged. [mask] supplies an image whose
  /// [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [gamma](https://pub.dev/documentation/image/latest/image/gamma.html).
  void gamma(
      {required num gamma,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = GammaCmd(subCommand,
        gamma: gamma, mask: mask, maskChannel: maskChannel);
  }

  /// Softens details with a Gaussian blur of [radius] pixels. [mask] supplies
  /// an image whose [maskChannel] controls local strength.
  /// [linearBlend] mixes sRGB colors in linear light.
  ///
  /// See the direct function
  /// [gaussianBlur](https://pub.dev/documentation/image/latest/image/gaussianBlur.html).
  void gaussianBlur(
      {required int radius,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = GaussianBlurCmd(subCommand,
        radius: radius,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Removes color by blending RGB toward pixel luminance. This preserves the
  /// channel layout of an RGB or RGBA image. Use `convert(numChannels: 1)` for
  /// single-channel storage. [amount] sets the strength from 0 to 1. [mask]
  /// supplies an image whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [grayscale](https://pub.dev/documentation/image/latest/image/grayscale.html).
  void grayscale(
      {num amount = 1,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = GrayscaleCmd(subCommand,
        amount: amount, mask: mask, maskChannel: maskChannel);
  }

  /// Produces an 8-bit image from the first HDR frame. By default, normalized
  /// colors are clamped to 0 through 1. Supply [exposure] in stops to apply
  /// highlight compression and gamma correction.
  ///
  /// See the direct function
  /// [hdrToLdr](https://pub.dev/documentation/image/latest/image/hdrToLdr.html).
  void hdrToLdr({num? exposure}) {
    subCommand = HdrToLdrCmd(subCommand, exposure: exposure);
  }

  /// Groups pixels into a honeycomb pattern. Increase the positive [size] for
  /// larger cells. [centerX] and [centerY] position the grid origin in pixels,
  /// near the top left by default. [amount] sets the strength from 0 to 1.
  /// [mask] supplies an image whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [hexagonPixelate](https://pub.dev/documentation/image/latest/image/hexagonPixelate.html).
  void hexagonPixelate(
      {int? centerX,
      int? centerY,
      int size = 5,
      num amount = 1,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = HexagonPixelateCmd(subCommand,
        centerX: centerX,
        centerY: centerY,
        size: size,
        amount: amount,
        mask: mask,
        maskChannel: maskChannel);
  }

  /// Creates a photographic negative by subtracting each RGB value from the
  /// maximum channel value. Alpha stays unchanged. [mask] supplies an image
  /// whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [invert](https://pub.dev/documentation/image/latest/image/invert.html).
  void invert({Command? mask, Channel maskChannel = Channel.luminance}) {
    subCommand = InvertCmd(subCommand, mask: mask, maskChannel: maskChannel);
  }

  /// Separates light pixels from dark ones using brightness on a 0 to 1 scale.
  /// Pixels below [threshold] become black and the rest become white. With
  /// [outputColor] enabled, only pixels strictly above the cutoff keep their
  /// color, and the rest become black. [amount] sets the strength from 0 to 1.
  /// [mask] supplies an image whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [luminanceThreshold](https://pub.dev/documentation/image/latest/image/luminanceThreshold.html).
  void luminanceThreshold(
      {num threshold = 0.5,
      bool outputColor = false,
      num amount = 1,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = LuminanceThresholdCmd(subCommand,
        threshold: threshold,
        outputColor: outputColor,
        amount: amount,
        mask: mask,
        maskChannel: maskChannel);
  }

  /// Tints the midtones with [color] while preserving black and white. The
  /// default tint is olive green. [amount] sets the strength from 0 to 1.
  /// [mask] supplies an image whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [monochrome](https://pub.dev/documentation/image/latest/image/monochrome.html).
  void monochrome(
      {Color? color,
      num amount = 1,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = MonochromeCmd(subCommand,
        color: color, amount: amount, mask: mask, maskChannel: maskChannel);
  }

  /// Adds random noise with strength [sigma] and distribution [type]. [mask]
  /// supplies an image whose [maskChannel] controls local strength.
  /// Pass a seeded [random] to reproduce the noise.
  ///
  /// See the direct function
  /// [noise](https://pub.dev/documentation/image/latest/image/noise.html).
  void noise(num sigma,
      {NoiseType type = NoiseType.gaussian,
      Random? random,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = NoiseCmd(subCommand, sigma,
        type: type, random: random, mask: mask, maskChannel: maskChannel);
  }

  /// Stretches channel values, including alpha, to the range between [min] and
  /// [max] in channel units. A constant input stays unchanged. [mask] supplies
  /// an image whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [normalize](https://pub.dev/documentation/image/latest/image/normalize.html).
  void normalize(
      {required num min,
      required num max,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = NormalizeCmd(subCommand,
        min: min, max: max, mask: mask, maskChannel: maskChannel);
  }

  /// Replaces square blocks of [size] pixels with a single color chosen by
  /// [mode]. [amount] sets the strength from 0 to 1. [mask] supplies an image
  /// whose [maskChannel] controls local strength.
  /// [linearBlend] mixes sRGB colors in linear light.
  ///
  /// See the direct function
  /// [pixelate](https://pub.dev/documentation/image/latest/image/pixelate.html).
  void pixelate(
      {required int size,
      PixelateMode mode = PixelateMode.upperLeft,
      num amount = 1,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = PixelateCmd(subCommand,
        size: size,
        mode: mode,
        amount: amount,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Reduces the first frame to a palette of up to [numberOfColors] colors
  /// using [method]. [dither] helps hide color bands. [ditherScanOrder]
  /// overrides [ditherSerpentine] and [ditherStrength] scales Bayer patterns.
  ///
  /// See the direct function
  /// [quantize](https://pub.dev/documentation/image/latest/image/quantize.html).
  void quantize({
    int numberOfColors = 256,
    QuantizeMethod method = QuantizeMethod.neuralNet,
    DitherKernel dither = DitherKernel.none,
    // Use ditherScanOrder: DitherScanOrder.serpentine instead.
    bool ditherSerpentine = false,
    DitherScanOrder? ditherScanOrder,
    double ditherStrength = 1.0,
  }) {
    subCommand = QuantizeCmd(subCommand,
        numberOfColors: numberOfColors,
        method: method,
        dither: dither,
        ditherScanOrder: ditherScanOrder ??
            (ditherSerpentine
                ? DitherScanOrder.serpentine
                : DitherScanOrder.raster),
        ditherStrength: ditherStrength);
  }

  /// Compresses the brightness range of a floating-point image in place.
  /// [mask] supplies an image whose [maskChannel] controls local strength.
  ///
  /// See the direct function
  /// [reinhardTonemap](https://pub.dev/documentation/image/latest/image/reinhardTonemap.html).
  void reinhardTonemap(
      {Command? mask, Channel maskChannel = Channel.luminance}) {
    subCommand =
        ReinhardTonemapCmd(subCommand, mask: mask, maskChannel: maskChannel);
  }

  /// Reassigns channels, for example to swap red and blue or use luminance as
  /// alpha.
  /// [red], [green], [blue] and [alpha] select the source channel for each
  /// output.
  ///
  /// See the direct function
  /// [remapColors](https://pub.dev/documentation/image/latest/image/remapColors.html).
  void remapColors(
      {Channel red = Channel.red,
      Channel green = Channel.green,
      Channel blue = Channel.blue,
      Channel alpha = Channel.alpha}) {
    subCommand = RemapColorsCmd(subCommand,
        red: red, green: green, blue: blue, alpha: alpha);
  }

  /// Multiplies red, green, blue and alpha by the matching normalized channels
  /// of [scale]. For example, `ColorRgba8(255, 255, 255, 128)` halves opacity
  /// on an RGBA image. [mask] supplies an image whose [maskChannel] controls
  /// local strength.
  ///
  /// See the direct function
  /// [scaleRgba](https://pub.dev/documentation/image/latest/image/scaleRgba.html).
  void scaleRgba(
      {required Color scale,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = ScaleRgbaCmd(subCommand,
        scale: scale, mask: mask, maskChannel: maskChannel);
  }

  /// Applies [kernel] horizontally and vertically in two passes. [mask]
  /// supplies an image whose [maskChannel] controls local strength.
  /// [linearBlend] mixes sRGB colors in linear light.
  ///
  /// See the direct function
  /// [separableConvolution](https://pub.dev/documentation/image/latest/image/separableConvolution.html).
  void separableConvolution(
      {required SeparableKernel kernel,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = SeparableConvolutionCmd(subCommand,
        kernel: kernel,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Gives the image the warm brown tint of an old photograph. [amount] sets
  /// the strength from 0 to 1. [mask] supplies an image whose [maskChannel]
  /// controls local strength.
  ///
  /// See the direct function
  /// [sepia](https://pub.dev/documentation/image/latest/image/sepia.html).
  void sepia(
      {num amount = 1,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = SepiaCmd(subCommand,
        amount: amount, mask: mask, maskChannel: maskChannel);
  }

  /// Highlights outlines to simulate a pencil drawing. [amount] sets the
  /// strength from 0 to 1. [mask] supplies an image whose [maskChannel]
  /// controls local strength.
  ///
  /// See the direct function
  /// [sketch](https://pub.dev/documentation/image/latest/image/sketch.html).
  void sketch(
      {num amount = 1,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = SketchCmd(subCommand,
        amount: amount, mask: mask, maskChannel: maskChannel);
  }

  /// Averages each pixel with its eight neighbors. [weight] gives the center
  /// pixel its relative influence. Use 1 for an even average or a larger value
  /// to retain more detail. Avoid -8, which makes the divisor zero. [mask]
  /// supplies an image whose [maskChannel] controls local strength.
  /// [linearBlend] mixes sRGB colors in linear light.
  ///
  /// See the direct function
  /// [smooth](https://pub.dev/documentation/image/latest/image/smooth.html).
  void smooth(
      {required num weight,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = SmoothCmd(subCommand,
        weight: weight,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Detects edges by measuring horizontal and vertical changes in brightness.
  /// Strong edges appear bright against a dark background. [amount] sets the
  /// strength from 0 to 1. [mask] supplies an image whose [maskChannel]
  /// controls local strength.
  ///
  /// See the direct function
  /// [sobel](https://pub.dev/documentation/image/latest/image/sobel.html).
  void sobel(
      {num amount = 1,
      Command? mask,
      Channel maskChannel = Channel.luminance}) {
    subCommand = SobelCmd(subCommand,
        amount: amount, mask: mask, maskChannel: maskChannel);
  }

  /// Stretches the image around ([centerX], [centerY]) in pixel coordinates.
  /// The default origin is the center of the frame. [mask] supplies an image
  /// whose [maskChannel] controls local strength.
  /// [interpolation] controls sampling between pixels. [linearBlend] mixes
  /// sRGB in linear light when interpolating.
  ///
  /// See the direct function
  /// [stretchDistortion](https://pub.dev/documentation/image/latest/image/stretchDistortion.html).
  void stretchDistortion(
      {int? centerX,
      int? centerY,
      Interpolation interpolation = Interpolation.nearest,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = StretchDistortionCmd(subCommand,
        centerX: centerX,
        centerY: centerY,
        interpolation: interpolation,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Fades the edges toward [color] between the [start] and [end] radii. This
  /// step defaults to an outer radius of 0.75 and strength of 0.8. [amount]
  /// sets the strength from 0 to 1. [mask] supplies an image whose
  /// [maskChannel] controls local strength.
  /// [linearBlend] mixes sRGB colors in linear light.
  ///
  /// See the direct function
  /// [vignette](https://pub.dev/documentation/image/latest/image/vignette.html).
  void vignette(
      {num start = 0.3,
      num end = 0.75,
      Color? color,
      num amount = 0.8,
      Command? mask,
      Channel maskChannel = Channel.luminance,
      bool linearBlend = false}) {
    subCommand = VignetteCmd(subCommand,
        start: start,
        end: end,
        color: color,
        amount: amount,
        mask: mask,
        maskChannel: maskChannel,
        linearBlend: linearBlend);
  }

  /// Runs [filter] on each frame. Return the modified frame or its
  /// replacement. For [executeThread], captured values must be transferable
  /// between isolates.
  ///
  /// ```dart
  /// final result = await (img.Command()
  ///       ..image(image)
  ///       ..filter((frame) => img.invert(frame)))
  ///     .getImage();
  /// ```
  void filter(FilterFunction filter) {
    subCommand = FilterCmd(subCommand, filter);
  }

  // Transform Commands

  /// Produces an upright copy, applying the EXIF rotation or reflection and
  /// removing the applied orientation tag. An image that is already upright is
  /// copied too.
  ///
  /// See the direct function
  /// [bakeOrientation](https://pub.dev/documentation/image/latest/image/bakeOrientation.html).
  void bakeOrientation() {
    subCommand = BakeOrientationCmd(subCommand);
  }

  /// Produces a square crop with a circular edge around ([centerX], [centerY]).
  /// The default center is the image midpoint. [radius] defaults to half the
  /// shorter side, rounded down. Enable [antialias] for a smooth edge and use
  /// RGBA for transparency.
  ///
  /// See the direct function
  /// [copyCropCircle](https://pub.dev/documentation/image/latest/image/copyCropCircle.html).
  void copyCropCircle(
      {int? radius, int? centerX, int? centerY, bool antialias = true}) {
    subCommand = CopyCropCircleCmd(subCommand,
        radius: radius,
        centerX: centerX,
        centerY: centerY,
        antialias: antialias);
  }

  /// Crops a rounded square of [size] pixels. Larger [exponent] values make
  /// the corners squarer.
  /// [centerX] and [centerY] default to the image center. [antialias] smooths
  /// the boundary.
  ///
  /// See the direct function
  /// [copyCropSquircle](https://pub.dev/documentation/image/latest/image/copyCropSquircle.html).
  void copyCropSquircle(
      {int? size,
      int? centerX,
      int? centerY,
      num exponent = 5,
      bool antialias = true}) {
    subCommand = CopyCropSquircleCmd(subCommand,
        size: size,
        centerX: centerX,
        centerY: centerY,
        exponent: exponent,
        antialias: antialias);
  }

  /// Produces a new crop of each frame from ([x], [y]) in pixels. The origin is
  /// clamped to the image. [width] and [height] are shortened at the right and
  /// bottom edges. Use [radius] for rounded corners and [antialias] to smooth
  /// them. Convert to RGBA first for transparent corners.
  ///
  /// See the direct function
  /// [copyCrop](https://pub.dev/documentation/image/latest/image/copyCrop.html).
  void copyCrop(
      {required int x,
      required int y,
      required int width,
      required int height,
      num radius = 0,
      bool antialias = true}) {
    subCommand = CopyCropCmd(subCommand,
        x: x,
        y: y,
        width: width,
        height: height,
        radius: radius,
        antialias: antialias);
  }

  /// Places the image on a larger canvas at [position]. Set both [newWidth]
  /// and [newHeight] or supply [padding] in pixels per side. [backgroundColor]
  /// fills the canvas before drawing. A matching [toImage] can supply the
  /// destination. Invalid sizing options throw [ArgumentError].
  ///
  /// See the direct function
  /// [copyExpandCanvas](https://pub.dev/documentation/image/latest/image/copyExpandCanvas.html).
  void copyExpandCanvas({
    int? newWidth,
    int? newHeight,
    int? padding,
    ExpandCanvasPosition position = ExpandCanvasPosition.center,
    Color? backgroundColor,
    Image? toImage,
  }) {
    if ((newWidth == null || newHeight == null) && padding == null) {
      throw ArgumentError('Either new dimensions or padding must be provided');
    }
    if (newWidth != null && newHeight != null && padding != null) {
      throw ArgumentError('Cannot provide both new dimensions and padding');
    }

    subCommand = CopyExpandCanvasCmd(
      subCommand,
      newWidth: newWidth,
      newHeight: newHeight,
      padding: padding,
      position: position,
      backgroundColor: backgroundColor,
      toImage: toImage,
    );
  }

  /// Produces a new image with each frame mirrored in [direction]. The original
  /// is unchanged.
  ///
  /// See the direct function
  /// [copyFlip](https://pub.dev/documentation/image/latest/image/copyFlip.html).
  void copyFlip({required FlipDirection direction}) {
    subCommand = CopyFlipCmd(subCommand, direction: direction);
  }

  /// Straightens a tilted rectangle by mapping [topLeft], [topRight],
  /// [bottomLeft] and [bottomRight] in source pixels to the four output
  /// corners.
  /// [interpolation] controls sampling between pixels. [linearBlend] mixes
  /// sRGB in linear light when interpolating.
  ///
  /// See the direct function
  /// [copyRectify](https://pub.dev/documentation/image/latest/image/copyRectify.html).
  void copyRectify(
      {required Point topLeft,
      required Point topRight,
      required Point bottomLeft,
      required Point bottomRight,
      Interpolation interpolation = Interpolation.nearest,
      bool linearBlend = false}) {
    subCommand = CopyRectifyCmd(subCommand,
        topLeft: topLeft,
        topRight: topRight,
        bottomLeft: bottomLeft,
        bottomRight: bottomRight,
        interpolation: interpolation,
        linearBlend: linearBlend);
  }

  /// Resizes a copy. Supply [width] or [height] alone to keep proportions.
  /// With both, set [maintainAspect] to fit and pad with [backgroundColor].
  /// [interpolation] controls quality and [proportionalResize] keeps the
  /// relative sizes of different-sized frames.
  /// [linearBlend] mixes sRGB in linear light when interpolating.
  ///
  /// See the direct function
  /// [copyResize](https://pub.dev/documentation/image/latest/image/copyResize.html).
  void copyResize(
      {int? width,
      int? height,
      bool? maintainAspect,
      Color? backgroundColor,
      Interpolation interpolation = Interpolation.nearest,
      bool linearBlend = false,
      bool proportionalResize = true}) {
    subCommand = CopyResizeCmd(subCommand,
        width: width,
        height: height,
        maintainAspect: maintainAspect,
        backgroundColor: backgroundColor,
        interpolation: interpolation,
        linearBlend: linearBlend,
        proportionalResize: proportionalResize);
  }

  /// Scales and center-crops each frame to [size] pixels per side. [radius]
  /// rounds the corners and [antialias] smooths their edges.
  /// [interpolation] controls sampling between pixels. [linearBlend] mixes
  /// sRGB in linear light when interpolating.
  ///
  /// See the direct function
  /// [copyResizeCropSquare](https://pub.dev/documentation/image/latest/image/copyResizeCropSquare.html).
  void copyResizeCropSquare(
      {required int size,
      num radius = 0,
      Interpolation interpolation = Interpolation.nearest,
      bool antialias = true,
      bool linearBlend = false}) {
    subCommand = CopyResizeCropSquareCmd(subCommand,
        size: size,
        radius: radius,
        interpolation: interpolation,
        antialias: antialias,
        linearBlend: linearBlend);
  }

  /// Rotates a copy of each frame by [angle] degrees clockwise. Negative
  /// angles turn counterclockwise.
  /// [interpolation] controls sampling between pixels. [linearBlend] mixes
  /// sRGB in linear light when interpolating.
  ///
  /// See the direct function
  /// [copyRotate](https://pub.dev/documentation/image/latest/image/copyRotate.html).
  void copyRotate(
      {required num angle,
      Interpolation interpolation = Interpolation.nearest,
      bool linearBlend = false}) {
    subCommand = CopyRotateCmd(subCommand,
        angle: angle, interpolation: interpolation, linearBlend: linearBlend);
  }

  /// Mirrors every frame in place along [direction]. Use `copyFlip` to
  /// preserve the source.
  ///
  /// See the direct function
  /// [flip](https://pub.dev/documentation/image/latest/image/flip.html).
  void flip({required FlipDirection direction}) {
    subCommand = FlipCmd(subCommand, direction: direction);
  }

  /// Crops a uniform border from all frames using the bounds of the first.
  /// [mode] chooses the background and [sides] chooses the edges. [fuzzy] sets
  /// color tolerance and [padding] retains a border in pixels. Defaults to
  /// transparent edges.
  ///
  /// See the direct function
  /// [trim](https://pub.dev/documentation/image/latest/image/trim.html).
  void trim(
      {TrimMode mode = TrimMode.transparent,
      Trim sides = Trim.all,
      num fuzzy = 0,
      int padding = 0}) {
    subCommand = TrimCmd(subCommand,
        mode: mode, sides: sides, fuzzy: fuzzy, padding: padding);
  }

  //

  /// Runs pending steps on the current isolate and returns this command. CPU
  /// work blocks the isolate. Await the result to catch exceptions and read
  /// [outputImage] or [outputBytes]. Use [setDirty] to repeat completed steps.
  Future<Command> execute() async {
    await subCommand.executeIfDirty();
    if (_subCommand != null) {
      outputImage = _subCommand!.outputImage;
      outputBytes = _subCommand!.outputBytes;
      outputObject = _subCommand!.outputObject;
    }
    return this;
  }

  /// Runs pending work in a new isolate on native platforms and returns this
  /// command with the results. Inputs are copied and captured values must be
  /// transferable. On the web work runs locally. Exceptions propagate to the
  /// caller.
  Future<Command> executeThread() async {
    final cmdOrThis = subCommand;
    if (cmdOrThis.dirty) {
      await executeCommandAsync(cmdOrThis).then((value) {
        cmdOrThis
          ..dirty = false
          ..outputImage = value.image
          ..outputBytes = value.bytes
          ..outputObject = value.object;
        if (_subCommand != null) {
          outputImage = _subCommand!.outputImage;
          outputBytes = _subCommand!.outputBytes;
          outputObject = _subCommand!.outputObject;
        }
      });
    }
    return this;
  }

  /// Runs pending steps with [execute] and returns the final image, or null if
  /// no image was produced.
  Future<Image?> getImage() async {
    await execute();
    return subCommand.outputImage;
  }

  /// Runs pending steps with [executeThread] and returns the final image, or
  /// null if no image was produced.
  Future<Image?> getImageThread() async {
    await executeThread();
    return outputImage;
  }

  /// Runs pending steps with [execute] and returns the final encoded bytes, or
  /// null if unavailable. End with a byte encoder such as [encodePng].
  Future<Uint8List?> getBytes() async {
    await execute();
    return outputBytes;
  }

  /// Runs pending steps with [executeThread] and returns the final encoded
  /// bytes, or null if unavailable. End with a step such as [encodeJpg].
  Future<Uint8List?> getBytesThread() async {
    await executeThread();
    return outputBytes;
  }

  @internal
  Future<void> executeIfDirty() async {
    if (dirty) {
      dirty = false;
      await executeCommand();
    }
  }

  @internal
  Future<void> executeCommand() async {}

  @internal
  Command get subCommand => _subCommand ?? this;

  @internal
  set subCommand(Command? cmd) {
    _subCommand = cmd;
    firstSubCommand ??= cmd;
  }

  /// Marks the pipeline and its input steps for execution again. Call after
  /// changing input data. Repeated in-place operations may modify the same
  /// image again.
  void setDirty() {
    dirty = true;
    var cmd = _subCommand;
    while (cmd != null) {
      cmd.dirty = true;
      cmd = cmd.input;
    }
  }
}
