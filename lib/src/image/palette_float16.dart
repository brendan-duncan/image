import 'dart:typed_data';

import '../color/format.dart';
import '../util/float16.dart';
import 'palette.dart';

class PaletteFloat16 extends Palette {
  final Uint16List data;

  PaletteFloat16(int numColors, int numChannels)
      : data = Uint16List(numColors * numChannels),
        super(numColors, numChannels);

  PaletteFloat16.from(PaletteFloat16 other)
      : data = Uint16List.fromList(other.data),
        super(other.numColors, other.numChannels);

  @override
  PaletteFloat16 clone() => PaletteFloat16.from(this);

  @override
  int get lengthInBytes => data.lengthInBytes;
  @override
  ByteBuffer get buffer => data.buffer;
  @override
  Format get format => Format.float16;
  @override
  num get maxChannelValue => 1.0;

  @override
  void set(int index, int channel, num value) {
    if (channel < numChannels) {
      index *= numChannels;
      data[index + channel] = Float16.doubleToFloat16(value.toDouble());
    }
  }

  @override
  void setRgb(int index, num r, num g, num b) {
    index *= numChannels;
    data[index] = Float16.doubleToFloat16(r.toDouble());
    // A 2 channel palette is grayscale+alpha; setRgb leaves alpha alone.
    if (numChannels > 2) {
      data[index + 1] = Float16.doubleToFloat16(g.toDouble());
      data[index + 2] = Float16.doubleToFloat16(b.toDouble());
    }
  }

  @override
  void setRgba(int index, num r, num g, num b, num a) {
    index *= numChannels;
    data[index] = Float16.doubleToFloat16(r.toDouble());
    if (numChannels == 2) {
      // A 2 channel palette is grayscale+alpha.
      data[index + 1] = Float16.doubleToFloat16(a.toDouble());
    } else if (numChannels > 2) {
      data[index + 1] = Float16.doubleToFloat16(g.toDouble());
      data[index + 2] = Float16.doubleToFloat16(b.toDouble());
      if (numChannels > 3) {
        data[index + 3] = Float16.doubleToFloat16(a.toDouble());
      }
    }
  }

  @override
  num get(int index, int channel) => channel < numChannels
      ? Float16.float16ToDouble(data[index * numChannels + channel])
      : 0.0;

  @override
  num getRed(int index) {
    index *= numChannels;
    return Float16.float16ToDouble(data[index]);
  }

  @override
  num getGreen(int index) {
    if (numChannels == 2) {
      return getRed(index);
    }
    if (numChannels < 2) {
      return 0.0;
    }
    index *= numChannels;
    return Float16.float16ToDouble(data[index + 1]);
  }

  @override
  num getBlue(int index) {
    if (numChannels == 2) {
      return getRed(index);
    }
    if (numChannels < 3) {
      return 0.0;
    }
    index *= numChannels;
    return Float16.float16ToDouble(data[index + 2]);
  }

  @override
  num getAlpha(int index) {
    // Palette without alpha channel is opaque as in PaletteUint8: when
    // getAlpha returned 0, pixel.a of image with this palette was 0
    if (numChannels < 4 && numChannels != 2) {
      return maxChannelValue;
    }
    index *= numChannels;
    return Float16.float16ToDouble(data[index + (numChannels == 2 ? 1 : 3)]);
  }

  @override
  void setRed(int index, num value) => set(index, 0, value);
  @override
  void setGreen(int index, num value) {
    if (numChannels > 2) {
      set(index, 1, value);
    }
  }

  @override
  void setBlue(int index, num value) {
    if (numChannels > 2) {
      set(index, 2, value);
    }
  }

  @override
  void setAlpha(int index, num value) =>
      set(index, numChannels == 2 ? 1 : 3, value);
}
