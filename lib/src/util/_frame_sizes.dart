import '../image/image.dart';
import '_internal.dart';

/// True if the frames of [image] don't all have the same size.
@internal
bool hasMixedFrameSizes(Image image) =>
    image.frames.any((f) => f.width != image.width || f.height != image.height);

/// The frame of [image] with the most pixels, the first of them if several do.
@internal
Image largestFrame(Image image) => image.frames
    .reduce((a, b) => b.width * b.height > a.width * a.height ? b : a);
