import '../color/color.dart';
import '../draw/draw_pixel.dart';
import '../image/image.dart';
import '../util/_without_palette.dart';

enum ExpandCanvasPosition {
  topLeft,
  topCenter,
  topRight,
  centerLeft,
  center,
  centerRight,
  bottomLeft,
  bottomCenter,
  bottomRight,
}

/// Places the image on a larger canvas at [position]. Set both [newWidth] and
/// [newHeight] or supply [padding] in pixels per side. [backgroundColor] fills
/// the canvas before drawing.
///
/// Returns a new canvas unless [toImage] supplies a matching destination,
/// which is modified and returned. Invalid sizing options, shrinking or a
/// mismatched destination throw [ArgumentError].
Image copyExpandCanvas(Image src,
    {int? newWidth,
    int? newHeight,
    int? padding,
    ExpandCanvasPosition position = ExpandCanvasPosition.center,
    Color? backgroundColor,
    Image? toImage}) {
  // Ensure either newWidth and newHeight or padding are provided
  if ((newWidth == null || newHeight == null) && padding == null) {
    throw ArgumentError('Either new dimensions or padding must be provided');
  } else if ((newWidth != null && newHeight != null) && padding != null) {
    throw ArgumentError('Cannot provide both new dimensions and padding');
  }

  // If padding is provided, calculate the new dimensions
  if (padding != null) {
    newWidth = src.width + padding * 2;
    newHeight = src.height + padding * 2;
  }

  // Convert the image if it has a palette
  final Image srcConverted = src.hasPalette ? withoutPalette(src) : src;

  // Check if new dimensions are larger or equal to the original image
  if (newWidth! < srcConverted.width || newHeight! < srcConverted.height) {
    throw ArgumentError(
        'New dimensions must be larger or equal to the original image');
  }

  // Check if the provided image has the correct dimensions
  if (toImage != null &&
      (toImage.width != newWidth || toImage.height != newHeight)) {
    throw ArgumentError('Provided image does not match the new dimensions');
  }

  // Create a new Image with the specified dimensions or use the provided image
  final Image expandedCanvas = toImage ??
      Image(
          width: newWidth,
          height: newHeight,
          format: srcConverted.format,
          numChannels: srcConverted.numChannels);

  // If a background color is provided, set all pixels to that color
  // If not, leave them transparent (default behavior)
  if (backgroundColor != null) {
    expandedCanvas.clear(backgroundColor);
  }

  // Define the position where the original image will be put on the new canvas
  int xPos, yPos;

  switch (position) {
    case ExpandCanvasPosition.topLeft:
      xPos = 0;
      yPos = 0;
      break;
    case ExpandCanvasPosition.topCenter:
      xPos = (newWidth - srcConverted.width) ~/ 2;
      yPos = 0;
      break;
    case ExpandCanvasPosition.topRight:
      xPos = newWidth - srcConverted.width;
      yPos = 0;
      break;
    case ExpandCanvasPosition.centerLeft:
      xPos = 0;
      yPos = (newHeight - srcConverted.height) ~/ 2;
      break;
    case ExpandCanvasPosition.center:
      xPos = (newWidth - srcConverted.width) ~/ 2;
      yPos = (newHeight - srcConverted.height) ~/ 2;
      break;
    case ExpandCanvasPosition.centerRight:
      xPos = newWidth - srcConverted.width;
      yPos = (newHeight - srcConverted.height) ~/ 2;
      break;
    case ExpandCanvasPosition.bottomLeft:
      xPos = 0;
      yPos = newHeight - srcConverted.height;
      break;
    case ExpandCanvasPosition.bottomCenter:
      xPos = (newWidth - srcConverted.width) ~/ 2;
      yPos = newHeight - srcConverted.height;
      break;
    case ExpandCanvasPosition.bottomRight:
      xPos = newWidth - srcConverted.width;
      yPos = newHeight - srcConverted.height;
      break;
  }

  // Copy the original image to the new frames/canvas
  for (var i = 0; i < srcConverted.numFrames; ++i) {
    final frame = srcConverted.frames[i];

    // Ensure the frame exists in the expanded canvas
    if (i >= expandedCanvas.numFrames) {
      // addFrame() copied first canvas frame without pixels, so later frames
      // had no backgroundColor and had channel count of first frame
      final added = toImage != null
          ? expandedCanvas.addFrame()
          : expandedCanvas.addFrame(Image(
              width: newWidth,
              height: newHeight,
              format: frame.format,
              numChannels: frame.numChannels));

      if (backgroundColor != null) {
        added.clear(backgroundColor);
      }
    }

    final expandedCanvasFrame = expandedCanvas.frames[i];
    // New canvas frame has duration 0, so duration of source frame is copied
    if (toImage == null || i > 0) {
      expandedCanvasFrame
        ..frameDuration = frame.frameDuration
        ..frameType = frame.frameType
        ..loopCount = frame.loopCount;
    }

    for (final p in frame) {
      // Skip if the pixel position is outside the bounds of the new canvas
      if (xPos + p.x >= newWidth || yPos + p.y >= newHeight) {
        continue;
      }
      if (p.a == p.maxChannelValue) {
        expandedCanvasFrame.setPixel(xPos + p.x, yPos + p.y, p);
      } else {
        drawPixel(expandedCanvasFrame, xPos + p.x, yPos + p.y, p);
      }
    }
  }

  // Preserve the source image's EXIF metadata.
  if (src.hasExif) {
    expandedCanvas.exif = src.exif.clone();
  }

  return expandedCanvas;
}
