import '../image/image.dart';
import 'flip.dart';

/// Returns a new image with each frame mirrored in [direction]. The original
/// is unchanged.
Image copyFlip(Image src, {required FlipDirection direction}) =>
    flip(src.clone(), direction: direction);
