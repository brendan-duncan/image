import 'dart:typed_data';

import '../color/format.dart';
import 'palette.dart';

class PaletteUint16 extends Palette {
  final Uint16List data;

  PaletteUint16(int numColors, int numChannels)
      : data = Uint16List(numColors * numChannels),
        super(numColors, numChannels);

  PaletteUint16.from(PaletteUint16 other)
      : data = Uint16List.fromList(other.data),
        super(other.numColors, other.numChannels);

  @override
  PaletteUint16 clone() => PaletteUint16.from(this);

  @override
  int get lengthInBytes => data.lengthInBytes;
  @override
  ByteBuffer get buffer => data.buffer;
  @override
  Format get format => Format.uint16;
  @override
  num get maxChannelValue => 0xffff;

  @override
  void set(int index, int channel, num value) {
    if (channel < numChannels) {
      index *= numChannels;
      data[index + channel] = value.toInt();
    }
  }

  @override
  void setRgb(int index, num r, num g, num b) {
    index *= numChannels;
    data[index] = r.toInt();
    // A 2 channel palette is grayscale+alpha; setRgb leaves alpha alone.
    if (numChannels > 2) {
      data[index + 1] = g.toInt();
      data[index + 2] = b.toInt();
    }
  }

  @override
  void setRgba(int index, num r, num g, num b, num a) {
    index *= numChannels;
    data[index] = r.toInt();
    if (numChannels == 2) {
      // A 2 channel palette is grayscale+alpha.
      data[index + 1] = a.toInt();
    } else if (numChannels > 2) {
      data[index + 1] = g.toInt();
      data[index + 2] = b.toInt();
      if (numChannels > 3) {
        data[index + 3] = a.toInt();
      }
    }
  }

  @override
  num get(int index, int channel) =>
      channel < numChannels ? data[index * numChannels + channel] : 0;

  @override
  num getRed(int index) {
    index *= numChannels;
    return data[index];
  }

  @override
  num getGreen(int index) {
    if (numChannels == 2) {
      return getRed(index);
    }
    if (numChannels < 2) {
      return 0;
    }
    index *= numChannels;
    return data[index + 1];
  }

  @override
  num getBlue(int index) {
    if (numChannels == 2) {
      return getRed(index);
    }
    if (numChannels < 3) {
      return 0;
    }
    index *= numChannels;
    return data[index + 2];
  }

  @override
  num getAlpha(int index) {
    // Palette without alpha channel is opaque as in PaletteUint8: when
    // getAlpha returned 0, pixel.a of 16-bit palette TIFF was 0 of 65535
    if (numChannels < 4 && numChannels != 2) {
      return maxChannelValue;
    }
    index *= numChannels;
    return data[index + (numChannels == 2 ? 1 : 3)];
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
