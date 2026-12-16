import '../color/color.dart';
import 'palette.dart';

/// The index to store in an image with palette [to] for the color [c].
///
/// A color with no palette, or a pixel of an image that uses [to] itself,
/// gives its index unchanged: on a palette image a plain color's first
/// channel is the index. A pixel of an image with a different palette is
/// matched by color instead, since its index refers to that other palette:
/// the same index if [to] has the same color there, which is the case for a
/// copy of the palette, and otherwise the index of the nearest color in [to].
num paletteIndexFor(Palette to, Color c) {
  final from = c.palette;
  if (from == null || identical(from, to)) {
    return c.index;
  }
  final i = c.index.toInt();
  final fm = from.maxChannelValue;
  final r = from.getRed(i) / fm;
  final g = from.numChannels >= 3 ? from.getGreen(i) / fm : r;
  final b = from.numChannels >= 3 ? from.getBlue(i) / fm : r;
  final a = from.numChannels >= 4 ? from.getAlpha(i) / fm : 1.0;

  final tm = to.maxChannelValue;
  final tc = to.numChannels;
  double dist(int j) {
    final tr = to.getRed(j) / tm;
    final dr = tr - r;
    final dg = (tc >= 3 ? to.getGreen(j) / tm : tr) - g;
    final db = (tc >= 3 ? to.getBlue(j) / tm : tr) - b;
    final da = (tc >= 4 ? to.getAlpha(j) / tm : 1.0) - a;
    return dr * dr + dg * dg + db * db + da * da;
  }

  if (i < to.numColors && dist(i) == 0) {
    return i;
  }
  var best = 0;
  var bestDist = double.infinity;
  for (var j = 0; j < to.numColors; ++j) {
    final d = dist(j);
    if (d < bestDist) {
      best = j;
      bestDist = d;
      if (d == 0) {
        break;
      }
    }
  }
  return best;
}
