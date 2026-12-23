import 'dart:typed_data';

import '../color/channel.dart';
import '../color/channel_iterator.dart';
import '../color/color.dart';
import '../color/format.dart';
import '../util/color_util.dart';
import '_palette_index.dart';
import 'image.dart';
import 'image_data_uint1.dart';
import 'palette.dart';
import 'pixel.dart';

class PixelUint1 extends Iterable<num> implements Pixel {
  int _x;
  int _y;
  int _index;
  int _bitIndex;
  int _rowOffset;
  @override
  final ImageDataUint1 image;

  PixelUint1.imageData(this.image)
      : _x = -1,
        _y = 0,
        _index = 0,
        _bitIndex = -1,
        _rowOffset = 0;

  PixelUint1.image(Image image)
      : _x = -1,
        _y = 0,
        _index = 0,
        _bitIndex = -1,
        _rowOffset = 0,
        image = image.data is ImageDataUint1
            ? image.data as ImageDataUint1
            : ImageDataUint1(0, 0, 0);

  PixelUint1.from(PixelUint1 other)
      : _x = other._x,
        _y = other._y,
        _index = other._index,
        _bitIndex = other._bitIndex,
        _rowOffset = other._rowOffset,
        image = other.image;

  @override
  PixelUint1 clone() => PixelUint1.from(this);

  @override
  int get length => palette?.numChannels ?? image.numChannels;

  int get numChannels => image.numChannels;

  @override
  bool get hasPalette => image.hasPalette;

  @override
  Palette? get palette => image.palette;

  @override
  int get width => image.width;

  @override
  int get height => image.height;

  Uint8List get data => image.data;

  int get imageLength => image.length;

  @override
  num get maxChannelValue => image.maxChannelValue;

  @override
  num get maxIndexValue => image.maxIndexValue;

  @override
  Format get format => Format.uint1;

  @override
  bool get isLdrFormat => image.isLdrFormat;

  @override
  bool get isHdrFormat => image.isHdrFormat;

  @override
  bool get isValid =>
      x >= 0 && x < (image.width - 1) && y >= 0 && y < (image.height - 1);

  @override
  int get x => _x;
  @override
  int get y => _y;

  /// The normalized x coordinate of the pixel, in the range \[0, 1\].
  @override
  num get xNormalized => width > 1 ? _x / (width - 1) : 0;

  /// The normalized y coordinate of the pixel, in the range \[0, 1\].
  @override
  num get yNormalized => height > 1 ? _y / (height - 1) : 0;

  /// Set the normalized coordinates of the pixel, in the range \[0, 1\].
  @override
  void setPositionNormalized(num x, num y) =>
      setPosition((x * (width - 1)).floor(), (y * (height - 1)).floor());

  @override
  void setPosition(int x, int y) {
    _x = x;
    _y = y;
    final bpp = image.numChannels;
    _rowOffset = _y * image.rowStride;
    _index = _rowOffset + ((_x * bpp) >> 3);
    _bitIndex = (_x * bpp) & 0x7;
  }

  @override
  Pixel get current => this;

  @override
  bool moveNext() {
    _x++;
    if (_x == width) {
      _x = 0;
      _y++;
      _bitIndex = 0;
      _rowOffset += image.rowStride;
      // _index++ read wrong byte for 3 channels in 10 of 40 widths, and after
      // in-place resize, where rowStride keeps width of original image
      _index = _rowOffset;
      return _y < height;
    }

    final nc = numChannels;
    if (palette != null || nc == 1) {
      _bitIndex++;
      if (_bitIndex > 7) {
        _bitIndex = 0;
        _index++;
      }
    } else {
      final bpp = image.numChannels;
      _bitIndex = (_x * bpp) & 0x7;
      _index = _rowOffset + ((_x * bpp) >> 3);
    }

    return _index < imageLength;
  }

  int _get(int ci) {
    var i = _index;
    var bi = 7 - (_bitIndex + ci);
    if (bi < 0) {
      bi += 8;
      i++;
    }
    if (i >= image.data.length) {
      return 0;
    }
    return (image.data[i] >> bi) & 0x1;
  }

  num _getChannel(int ci) => palette == null
      ? numChannels > ci
          ? _get(ci)
          : 0
      : palette!.get(_get(0), ci);

  void _setChannel(int ci, num value) {
    if (ci >= image.numChannels) {
      return;
    }

    var i = _index;
    var bi = 7 - (_bitIndex + ci);
    if (bi < 0) {
      i++;
      bi += 8;
    }

    var v = data[i];
    final vi = value.toInt().clamp(0, 1);
    const msk = [0xfe, 0xfd, 0xfb, 0xf7, 0xef, 0xdf, 0xbf, 0x7f];
    final mask = msk[bi];
    v = (v & mask) | (vi << bi);
    data[i] = v;
  }

  @override
  num operator [](int ci) => _getChannel(ci);

  @override
  void operator []=(int ci, num value) => _setChannel(ci, value);

  @override
  num get index => _get(0);
  @override
  set index(num i) => _setChannel(0, i);

  @override
  num get r => _getChannel(0);
  @override
  set r(num r) => _setChannel(0, r);

  @override
  num get g => numChannels == 2 ? _getChannel(0) : _getChannel(1);
  @override
  set g(num g) {
    // A 2 channel image is grayscale+alpha, and only r sets the gray.
    if (numChannels != 2) {
      _setChannel(1, g);
    }
  }

  @override
  num get b => numChannels == 2 ? _getChannel(0) : _getChannel(2);
  @override
  set b(num b) {
    if (numChannels != 2) {
      _setChannel(2, b);
    }
  }

  @override
  // palette.get returns 0 for channel 3 of 3-channel palette, and
  // PixelUint8.a returns 255 for it, so alpha is read with getAlpha
  num get a => palette != null
      ? palette!.getAlpha(_get(0))
      : numChannels == 2
          ? _getChannel(1)
          : numChannels < 4
              ? maxChannelValue
              : _getChannel(3);
  @override
  set a(num a) => _setChannel(numChannels == 2 ? 1 : 3, a);

  @override
  num get rNormalized => r / maxChannelValue;
  @override
  set rNormalized(num v) => r = v * maxChannelValue;

  @override
  num get gNormalized => g / maxChannelValue;
  @override
  set gNormalized(num v) => g = v * maxChannelValue;

  @override
  num get bNormalized => b / maxChannelValue;
  @override
  set bNormalized(num v) => b = v * maxChannelValue;

  @override
  num get aNormalized => a / maxChannelValue;
  @override
  set aNormalized(num v) => a = v * maxChannelValue;

  @override
  num get luminance => numChannels == 2 ? r : getLuminance(this);
  @override
  num get luminanceNormalized =>
      numChannels == 2 ? rNormalized : getLuminanceNormalized(this);

  @override
  num getChannel(Channel channel) => channel == Channel.luminance
      ? luminance
      // A 2 channel image is grayscale+alpha, so the color channels are
      // the gray sample and alpha is channel 1.
      : numChannels == 2
          ? (channel == Channel.alpha ? a : r)
          : channel.index < numChannels
              ? _getChannel(channel.index)
              : 0;

  @override
  num getChannelNormalized(Channel channel) =>
      getChannel(channel) / maxChannelValue;

  @override
  void set(Color c) {
    if (image.hasPalette) {
      index = paletteIndexFor(image.palette!, c);
    } else {
      r = c.r;
      g = c.g;
      b = c.b;
      a = c.a;
    }
  }

  @override
  void setRgb(num r, num g, num b) {
    final nc = image.numChannels;
    if (nc > 0) {
      _setChannel(0, r);
      // A 2 channel image is grayscale+alpha; setRgb leaves alpha alone.
      if (nc > 2) {
        _setChannel(1, g);
        _setChannel(2, b);
      }
    }
  }

  @override
  void setRgba(num r, num g, num b, num a) {
    final nc = image.numChannels;
    if (nc > 0) {
      _setChannel(0, r);
      if (nc == 2) {
        // A 2 channel image is grayscale+alpha.
        _setChannel(1, a);
      } else if (nc > 2) {
        _setChannel(1, g);
        _setChannel(2, b);
        if (nc > 3) {
          _setChannel(3, a);
        }
      }
    }
  }

  @override
  ChannelIterator get iterator => ChannelIterator(this);

  @override
  bool operator ==(Object other) {
    if (other is PixelUint1) {
      return hashCode == other.hashCode;
    }
    if (other is List<int>) {
      final nc = palette != null ? palette!.numChannels : numChannels;
      if (other.length != nc) {
        return false;
      }
      if (_getChannel(0) != other[0]) {
        return false;
      }
      if (nc > 1) {
        if (_getChannel(1) != other[1]) {
          return false;
        }
        if (nc > 2) {
          if (_getChannel(2) != other[2]) {
            return false;
          }
          if (nc > 3) {
            if (_getChannel(3) != other[3]) {
              return false;
            }
          }
        }
      }
      return true;
    }
    return false;
  }

  @override
  int get hashCode => Object.hashAll(toList());

  @override
  Color convert({Format? format, int? numChannels, num? alpha}) =>
      convertColor(this,
          format: format, numChannels: numChannels, alpha: alpha);
}
