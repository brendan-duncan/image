import '../exif/exif_data.dart';
import '../image/image.dart';
import 'copy_rotate.dart';
import 'flip.dart';

/// Returns an upright copy, applying the EXIF rotation or reflection and
/// removing the applied orientation tag. An image that is already upright is
/// copied too.
Image bakeOrientation(Image image) {
  if (!image.exif.imageIfd.hasOrientation ||
      image.exif.imageIfd.orientation == 1) {
    return Image.from(image);
  }

  // Rotations make a new image, so they read straight from [image]; flips
  // work in place, on a copy.
  final orientation = image.exif.imageIfd.orientation;
  final Image baked;
  switch (orientation) {
    case 2:
      baked = flipHorizontal(Image.from(image));
      break;
    case 3:
      baked = flip(Image.from(image), direction: FlipDirection.both);
      break;
    case 4:
      // Rotating 180 degrees and flipping horizontally is a vertical flip.
      baked = flipVertical(Image.from(image));
      break;
    case 5:
      baked = flipHorizontal(copyRotate(image, angle: 90));
      break;
    case 6:
      baked = copyRotate(image, angle: 90);
      break;
    case 7:
      baked = flipHorizontal(copyRotate(image, angle: -90));
      break;
    case 8:
      baked = copyRotate(image, angle: -90);
      break;
    default:
      baked = Image.from(image);
      break;
  }

  // Copy all exif data except for orientation
  baked.exif = ExifData.from(image.exif);
  baked.exif.imageIfd.orientation = null;
  return baked;
}
