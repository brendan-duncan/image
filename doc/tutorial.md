# Tutorial

This tutorial walks through the basics: adding the library, decoding an image, inspecting and processing it,
and encoding the result. It also includes recipes for common tasks and a glossary.

- [Setup](#setup)
- [Decode an image](#decode-an-image)
- [Inspect an image](#inspect-an-image)
- [Process an image](#process-an-image)
- [Encode and save](#encode-and-save)
- [Work with pixels](#work-with-pixels)
- [Run work in the background](#run-work-in-the-background)
- [Use the library on the web](#use-the-library-on-the-web)
- [Recipes](#recipes)
- [Image terms](#image-terms)

## Setup

Add the package:

```
dart pub add image
```

(or `flutter pub add image` in a Flutter project), then import it:

```dart
import 'package:image/image.dart' as img;
```

The examples here use the `img` prefix. It's optional, but it avoids name clashes, such as with Flutter's own
`Image` widget and `dart:ui`'s `Image`.

The library is pure Dart, so it works anywhere Dart runs: command-line apps, servers, Flutter (mobile, desktop
and web), and the browser. Functions that read or write files need `dart:io`; on the web, work with bytes instead.

## Decode an image

Decoding turns encoded file bytes (JPEG, PNG, ...) into an [Image](image_data.md). The decode functions
can return `null`, so always check the result. Invalid, truncated or oversized data can also throw
`ImageException`. Catch it when decoding files you don't control. File access can throw
`FileSystemException`, and invalid options such as `decodeJpg(bytes, scale: 3)` throw `ArgumentError`.
See [size limits](formats.md#size-limits) for the default pixel budget and how to change it.

```dart
import 'dart:io';
import 'package:image/image.dart' as img;

Future<void> main() async {
  // From a file (dart:io only). The format is chosen from the file extension,
  // falling back to detecting it from the data if that decoder returns null.
  // A missing file throws a FileSystemException.
  final image = await img.decodeImageFile('photo.jpg');
  if (image == null) {
    print('Could not decode photo.jpg');
    return;
  }

  // From bytes, when you know the format: the fastest option.
  final bytes = await File('photo.jpg').readAsBytes();
  final jpg = img.decodeJpg(bytes);

  // Use the first decoder that recognizes the bytes.
  final any = img.decodeImage(bytes);

  // From bytes, choosing the decoder by a file name.
  final named = img.decodeNamedImage('photo.jpg', bytes);
}
```

There is a decoder for each format: `decodeJpg`, `decodePng`, `decodeGif`, `decodeWebP`, `decodeBmp`,
`decodeTiff`, `decodeTga`, `decodeIco`, `decodePsd`, `decodeExr`, `decodeFarbfeld`, `decodePnm` and `decodePvr`.
Each has a `...File` version that reads a path. See [Image Formats](formats.md) for their options.

Two options are worth knowing about early:

```dart
// Decode a JPEG at 1/2, 1/4 or 1/8 size: much faster for thumbnails.
final preview = img.decodeJpg(bytes, scale: 4);
// Read the first stored frame of an animated GIF.
final firstFrame = img.decodeGif(gifBytes, frame: 0);
```

## Inspect an image

```dart
print(image.width); // Width in pixels.
print(image.height); // Height in pixels.
print(image.numChannels); // 3 for RGB, 4 for RGBA.
print(image.hasAlpha); // True if there is an alpha channel.
print(image.format); // The channel data type, such as Format.uint8.
print(image.hasPalette); // True for indexed images, such as most GIFs.
print(image.numFrames); // More than 1 for animations.
if (image.hasExif) {
  print(image.exif.imageIfd.orientation); // Camera orientation, if any.
}
```

Most images decode to 8-bit RGB or RGBA, but not all: GIFs decode to indexed images, 16-bit PNGs to `uint16`,
and EXR files to floating point. If your code expects a particular layout, [convert](image_data.md#converting-images)
the image:

```dart
final rgba = image.convert(format: img.Format.uint8, numChannels: 4);
```

## Process an image

Functions come in two styles:

- **Copy functions**, whose names mostly start with `copy` (`copyResize`, `copyCrop`, `copyRotate`, ...), return a
  new image and leave the source unchanged. `trim` and `bakeOrientation` also return a new image.
- **In-place functions**, including most [filters](filters.md) (`grayscale`, `gaussianBlur`, `adjustColor`, ...),
  [drawing functions](draw.md) and `flip`, modify the image you pass and return that same image. A few filters
  (`dropShadow`, `bumpToNormal`, `hdrToLdr`, `quantize`, `ditherImage`) return a new image, and palette images
  come back as a new converted image, so always use the result; see
  [Filters modify the image in place](filters.md#filters-modify-the-image-in-place).

```dart
// Resize to 800 pixels wide, keeping the aspect ratio. Returns a new image.
final resized = img.copyResize(image,
    width: 800, interpolation: img.Interpolation.linear);

// Crop a 400x300 region. Returns a new image.
final cropped = img.copyCrop(resized, x: 100, y: 50, width: 400, height: 300);

// Rotate 90 degrees. Returns a new image.
final rotated = img.copyRotate(cropped, angle: 90);

// Keep each result in case a filter needs to convert a palette image.
final adjusted = img.adjustColor(rotated, contrast: 1.2, saturation: 1.1);
final blurred = img.gaussianBlur(adjusted, radius: 2);

// Draw on it, also in place.
img.drawString(blurred, 'Hello', font: img.arial24, x: 10, y: 10,
    color: img.ColorRgb8(255, 255, 255));
img.fillRect(blurred,
    x1: 10, y1: 50, x2: 110, y2: 80, color: img.ColorRgba8(255, 0, 0, 128));
```

To keep the original when using an in-place function, work on a copy: `img.grayscale(image.clone())`.

Photos from phones often store their rotation in EXIF data rather than rotating the pixels. `copyResize` applies
that orientation automatically; for other operations use `final upright = img.bakeOrientation(image);` first. See
[Transform Functions](transform.md) and [EXIF Data](exif.md).

## Encode and save

Encoders turn an Image back into file bytes:

```dart
final jpg = img.encodeJpg(image, quality: 85); // Uint8List
final png = img.encodePng(image);
final webp = img.encodeWebP(image, lossless: false, quality: 75);
final gif = img.encodeGif(image);
// Choose the encoder from a file name.
final bytes = img.encodeNamedImage('out.png', image);
```

With `dart:io` you can write the bytes yourself, or let the library do it:

```dart
await File('out.jpg').writeAsBytes(img.encodeJpg(image, quality: 85));
// Or, encoding by the file extension:
await img.encodeImageFile('out.png', image);
// Or with a specific encoder and its options:
await img.encodeJpgFile('out.jpg', image, quality: 85);
```

`encodeImageFile` and the `encode...File` functions return `false` on the web, where there is no file system,
and `encodeImageFile` also returns `false` for an extension with no encoder. With `dart:io`, a failed write
throws a `FileSystemException`.

## Work with pixels

You can read and write pixels directly. An Image is iterable, giving a [Pixel](image_data.md#pixel-access) for each
position:

```dart
final image = img.Image(width: 256, height: 256); // 8-bit RGB, all black.
for (final pixel in image) {
  pixel
    ..r = pixel.x // Red increases to the right.
    ..g = pixel.y; // Green increases downward.
}
image.setPixelRgb(10, 10, 255, 255, 255); // Set one pixel to white.
final p = image.getPixel(10, 10);
print('${p.r}, ${p.g}, ${p.b}');
```

See [Image Data](image_data.md) for formats, channels, palettes and colors.

## Run work in the background

Decoding, processing and encoding large images can take a noticeable time. In an app, run that work off the main
isolate so the UI stays responsive. The [Command API](commands.md) can run a whole pipeline on a separate isolate:

```dart
Future<void> makeThumbnail() async {
  await (img.Command()
        ..decodeImageFile('photo.jpg')
        ..copyResize(width: 120)
        ..gaussianBlur(radius: 1)
        ..writeToFile('thumbnail.png'))
      .executeThread(); // Runs on a separate isolate where supported.
}
```

Or wrap direct calls in `Isolate.run` (Dart VM and Flutter native, not the web):

```dart
import 'dart:isolate';
import 'dart:typed_data';

Future<Uint8List> thumbnailBytes(Uint8List jpegBytes) => Isolate.run(() {
      final image = img.decodeJpg(jpegBytes, scale: 4)!;
      final thumb = img.copyResize(image, width: 200);
      return img.encodeJpg(thumb, quality: 85);
    });
```

See [Performance](performance.md) for more ways to make processing faster and use less memory.

## Use the library on the web

In the browser there is no file system, so use the byte-based functions (`decodeImage`, `encodePng`, ...), and get
bytes from a network request, a file input, or a canvas. The `...File` functions return `null` or `false` there,
and `Command.executeThread` runs on the main thread.

The examples below use [package:web](https://pub.dev/packages/web) (`dart pub add web`).

### Read an image from a canvas

```dart
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:web/web.dart' as web;

img.Image imageFromCanvas(web.HTMLCanvasElement canvas) {
  final w = canvas.width;
  final h = canvas.height;
  final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D;
  final data = ctx.getImageData(0, 0, w, h).data.toDart; // RGBA bytes
  return img.Image.fromBytes(
      width: w, height: h, bytes: data.buffer, numChannels: 4);
}
```

### Draw an image onto a canvas

```dart
void drawImageOnCanvas(web.HTMLCanvasElement canvas, img.Image image) {
  // Canvas ImageData is 8-bit RGBA.
  final rgba = image.convert(format: img.Format.uint8, numChannels: 4);
  final bytes = Uint8ClampedList.fromList(rgba.toUint8List());
  final imageData = web.ImageData(bytes.toJS, rgba.width, rgba.height.toJS);
  canvas
    ..width = rgba.width
    ..height = rgba.height;
  (canvas.getContext('2d') as web.CanvasRenderingContext2D)
      .putImageData(imageData, 0, 0);
}
```

### Load an image over the network

```dart
import 'package:http/http.dart' as http;

Future<img.Image?> loadImage(String url) async {
  final response = await http.get(Uri.parse(url));
  return img.decodeImage(response.bodyBytes);
}
```

This works on every platform, not only the web.

## Recipes

### Load a JPEG, resize it, and save a thumbnail

```dart
import 'dart:io';
import 'package:image/image.dart' as img;

Future<void> main() async {
  final bytes = await File('test.jpg').readAsBytes();
  // Decoding at a reduced scale is faster when the result will be small.
  final image = img.decodeJpg(bytes, scale: 2);
  if (image == null) {
    return;
  }
  // Resize to 120 pixels wide, keeping the aspect ratio.
  final thumbnail = img.copyResize(image,
      width: 120, interpolation: img.Interpolation.average);
  await img.encodeJpgFile('thumbnail-test.jpg', thumbnail, quality: 85);
}
```

### Create an image, draw some text, and save it as a PNG

```dart
import 'package:image/image.dart' as img;

Future<void> main() async {
  await (img.Command()
        // An 8-bit RGB image.
        ..createImage(width: 256, height: 256)
        // Fill it with blue.
        ..fill(color: img.ColorRgb8(0, 0, 255))
        // Draw text with the built-in 24pt Arial font.
        ..drawString('Hello World', font: img.arial24, x: 0, y: 0)
        // Draw a red line.
        ..drawLine(
            x1: 0,
            y1: 0,
            x2: 256,
            y2: 256,
            color: img.ColorRgb8(255, 0, 0),
            thickness: 3)
        // Blur the image.
        ..gaussianBlur(radius: 10)
        // Save it as a PNG.
        ..writeToFile('test.png'))
      .execute();
}
```

### Use the grayscale of an image as its alpha channel

```dart
import 'package:image/image.dart' as img;

img.Image grayscaleAlpha(img.Image image) {
  // Use 8-bit RGBA so the output can store 256 levels of opacity.
  final rgba = image.convert(format: img.Format.uint8, numChannels: 4);
  // Copy the luminance (brightness) of each pixel into its alpha channel.
  return img.remapColors(rgba, alpha: img.Channel.luminance);
}

Future<void> main() async {
  final image = await img.decodeImageFile('photo.jpg');
  if (image == null) return;
  await img.encodePngFile('masked.png', grayscaleAlpha(image));
}
```

### Save the frames of a GIF animation as PNG files

```dart
import 'package:image/image.dart' as img;

Future<void> main() async {
  final anim = await img.decodeGifFile('animated.gif');
  if (anim == null) {
    return;
  }
  // frames holds every frame; a still image has a single frame, itself.
  for (final frame in anim.frames) {
    // Frame zero also owns the animation. Write just its pixels.
    await img.encodePngFile('animated_${frame.frameIndex}.png', frame,
        singleFrame: true);
  }
}
```

See [Animated Images](animation.md) for more.

### Trim a directory of images using the trim of the first image

```dart
import 'dart:io';
import 'package:image/image.dart' as img;

Future<void> main(List<String> args) async {
  final path = args[0];
  List<int>? trimRect;
  for (final f in Directory(path).listSync()) {
    if (f is! File) {
      continue;
    }
    final image = img.decodeImage(await f.readAsBytes());
    if (image == null) {
      continue;
    }
    // findTrim returns [x, y, width, height].
    trimRect ??= img.findTrim(image, mode: img.TrimMode.transparent);
    final trimmed = img.copyCrop(image,
        x: trimRect[0], y: trimRect[1], width: trimRect[2], height: trimRect[3]);
    final name = f.uri.pathSegments.last;
    await img.encodeImageFile('$path/trimmed-$name', trimmed);
  }
}
```

### Split an image into tiles

```dart
import 'package:image/image.dart' as img;

List<img.Image> splitImage(img.Image image, int columns, int rows) {
  if (columns < 1 || rows < 1 || columns > image.width || rows > image.height) {
    throw ArgumentError('Each tile must contain at least one pixel.');
  }
  final tiles = <img.Image>[];
  for (var row = 0; row < rows; row++) {
    final y = row * image.height ~/ rows;
    final bottom = (row + 1) * image.height ~/ rows;
    for (var col = 0; col < columns; col++) {
      final x = col * image.width ~/ columns;
      final right = (col + 1) * image.width ~/ columns;
      tiles.add(img.copyCrop(image,
          x: x, y: y, width: right - x, height: bottom - y));
    }
  }
  return tiles;
}

Future<void> main() async {
  final image = await img.decodeImageFile('photo.jpg');
  if (image == null) return;
  final tiles = splitImage(image, 3, 2);
  for (var i = 0; i < tiles.length; i++) {
    await img.encodePngFile('tile_$i.png', tiles[i]);
  }
}
```

Computing each boundary from the full image size spreads any leftover pixels across the grid.
For example, 10 pixels split into three columns gives widths of 3, 3 and 4.

## Image terms

| Term | What it means in this library |
|---|---|
| Channel | One value per pixel. RGB has red, green and blue channels. RGBA adds [alpha](color.md). |
| Alpha | Opacity. In an 8-bit image, 0 is transparent, 255 is opaque and 128 is about half opaque. |
| Luminance | A measure of brightness that gives green more weight than red or blue. Many [masks](filters.md#masks) use it to control filter strength. |
| Palette | A table of colors. An [indexed image](image_data.md#palettes) stores the position of a color in the table at each pixel. |
| Interpolation | How a [resize or rotation](transform.md#interpolation) chooses colors between pixels. Nearest picks one pixel. Linear blends nearby pixels. |
| Convolution | A weighted combination of neighboring pixels. The weights, called a kernel, can [blur, sharpen or detect edges](filters.md#convolution). |
| Quantization | Reducing the number of distinct colors, for example to fit a [GIF palette](color_quantization.md). |
| Dithering | Arranging available colors in fine patterns so a gradient looks smoother after quantization. |
| Color space | A way of interpreting channel values as colors. [sRGB and linear light](color.md#blending-in-linear-light) give different results when averaging colors. |
