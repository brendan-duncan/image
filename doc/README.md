# Dart Image Library

The Dart Image Library loads, saves and manipulates images in many file formats. It's written in pure Dart, so
it works in command-line apps, servers, Flutter (mobile, desktop and web) and the browser.

## Getting started

- [Tutorial](tutorial.md): add the library, decode, inspect, process and encode images, with recipes.
- [Image terms](tutorial.md#image-terms) explains channels, alpha, color spaces, interpolation and other common terms.
- [Flutter](flutter.md): use the library in Flutter apps, off the UI thread, and convert to and from `dart:ui` images.
- [Migrating from Version 3](migration.md): map the version 3 API to the current one.

## Guides

- [Image Formats](formats.md): supported file formats, decoders, encoders and their options.
- [Image Data](image_data.md): the `Image` class, pixel formats, channels, palettes, colors and pixel access.
- [Color Spaces and Alpha](color.md): sRGB and linear light, color profiles, and transparency.
- [Commands and Async Execution](commands.md): chain operations and run them on a separate isolate.
- [Image Processing](filters.md): color adjustment, blur, effects and other filters.
- [Color Quantization and Dithering](color_quantization.md): reduce an image to a palette, with dithering.
- [Transform Functions](transform.md): resize, crop, rotate, flip and trim.
- [Drawing Functions](draw.md): lines, shapes, fills, text and compositing.
- [Font Rendering](fonts.md): draw text with the built-in or your own bitmap fonts.
- [EXIF Data](exif.md): read and write EXIF metadata, including orientation.
- [High Dynamic Range Images](hdr.md): floating point images and tone mapping.
- [Animated Images](animation.md): decode, create and encode animated GIF, PNG and WebP images.
- [Performance](performance.md): make decoding and processing faster and use less memory, on phones and desktops.
- [Decoding Untrusted Images](security.md): safely decode images from users or the internet.

## Reference

- [API reference](https://pub.dev/documentation/image/latest): every class and function.
- [Changelog](https://github.com/brendan-duncan/image/blob/main/CHANGELOG.md)
- [Issues](https://github.com/brendan-duncan/image/issues)

## Checking documentation

From the repository root, run these commands after `dart pub get`.

```sh
dart analyze --fatal-infos
dart doc --dry-run
dart run tool/check_docs.dart
```

The checker follows the exports of `lib/image.dart`. It requires a nonempty Dartdoc comment on each
public top-level function and declared method, with a `[parameterName]` reference for every named
parameter. It skips overrides, operators, constructors, property accessors and declarations marked
`@internal`.

Start each comment with what the caller can do. Describe units and useful values, whether the input
changes, what comes back, and how failures are reported. Mention frame selection, palette conversion
or precision loss when relevant.

The checker runs complete Dart programs in the README and tutorial in a temporary directory with
sample images. Fenced Dart examples in API comments run as statements inside an async function with
the `img` import, a fresh 8-bit RGB `image` and JPEG `bytes`. The checker also verifies the alpha
channel in the masking recipe, the dimensions of the tiles and the still PNGs exported from a GIF.
