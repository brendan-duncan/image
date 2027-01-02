import 'dart:convert';
import 'dart:typed_data';

import '../util/rational.dart';
import 'exif_tag.dart';
import 'ifd_container.dart';
import 'ifd_value.dart';

/// An EXIF IfdDirectory stores a collection of IFD tags and values.
class IfdDirectory {
  final data = <int, IfdValue>{};
  final sub = IfdContainer();

  IfdDirectory();

  IfdDirectory.from(IfdDirectory other) {
    copy(other);
  }

  Iterable<int> get keys => data.keys;

  Iterable<IfdValue> get values => data.values;

  bool get isEmpty => data.isEmpty && sub.isEmpty;

  /// Copies the tags and nested directories into a new directory.
  IfdDirectory clone() => IfdDirectory.from(this);

  /// Merges copies of the tags and subdirectories from [other] into this
  /// directory. Matching entries are replaced and unrelated entries remain.
  void copy(IfdDirectory other) {
    other.data.forEach((tag, value) => data[tag] = value.clone());
    other.sub.directories
        .forEach((tag, value) => sub.directories[tag] = value.clone());
  }

  /// The size in bytes of the data written by this directory. Can be used to
  /// calculate end-of-block offsets.
  int getDataSize() {
    final numEntries = values.length;
    var dataOffset = 2 + (12 * numEntries) + 4;
    for (var value in values) {
      final dataSize = value.dataSize;
      if (dataSize > 4) {
        dataOffset += dataSize;
      }
    }
    // storage for sub-ifd blocks
    for (var subName in sub.keys) {
      final subIfd = sub[subName];
      var subSize = 2 + (12 * subIfd.values.length) + 4;
      for (var value in subIfd.values) {
        final dataSize = value.dataSize;
        if (dataSize > 4) {
          subSize += dataSize;
        }
      }
      dataOffset += subSize;
    }
    return dataOffset;
  }

  /// Checks for the numeric [tag] in this directory only.
  bool containsKey(int tag) => data.containsKey(tag);

  IfdValue? operator [](Object? tag) {
    if (tag is String) {
      tag = exifTagNameToID[tag];
    }
    if (tag is num) {
      return data[tag];
    }
    return null;
  }

  void operator []=(Object? tag, Object? value) {
    if (tag is String) {
      tag = exifTagNameToID[tag];
    }
    if (tag is! int) {
      return;
    }

    if (value == null) {
      data.remove(tag);
    } else {
      if (value is IfdValue) {
        data[tag] = value;
      } else {
        final tagInfo = exifImageTags[tag];
        if (tagInfo != null) {
          final tagType = tagInfo.type;
          //final tagCount = tagInfo.count;
          switch (tagType) {
            case IfdValueType.byte:
              if (value is List<int>) {
                data[tag] = IfdByteValue.list(Uint8List.fromList(value));
              } else if (value is num) {
                data[tag] = IfdByteValue(value.toInt());
              }
              break;
            case IfdValueType.ascii:
              if (value is String) {
                data[tag] = IfdValueAscii(value);
              }
              break;
            case IfdValueType.short:
              if (value is List<int>) {
                data[tag] = IfdValueShort.list(Uint16List.fromList(value));
              } else if (value is num) {
                data[tag] = IfdValueShort(value.toInt());
              }
              break;
            case IfdValueType.long:
              if (value is List<int>) {
                data[tag] = IfdValueLong.list(Uint32List.fromList(value));
              } else if (value is num) {
                data[tag] = IfdValueLong(value.toInt());
              }
              break;
            case IfdValueType.rational:
              if (value is List<Rational>) {
                data[tag] = IfdValueRational.list(value);
              } else if (value is List<int> && value.length == 2) {
                data[tag] = IfdValueRational(value[0], value[1]);
              } else if (value is Rational) {
                data[tag] = IfdValueRational.from(value);
              } else if (value is List<List<int>>) {
                data[tag] = IfdValueRational.list(List<Rational>.generate(
                    value.length,
                    (index) => Rational(value[index][0], value[index][1])));
              }
              break;
            case IfdValueType.sByte:
              if (value is List<int>) {
                data[tag] = IfdValueSByte.list(Int8List.fromList(value));
              } else if (value is num) {
                data[tag] = IfdValueSByte(value.toInt());
              }
              break;
            case IfdValueType.undefined:
              if (value is List<int>) {
                data[tag] = IfdValueUndefined.list(Uint8List.fromList(value));
              }
              break;
            case IfdValueType.sShort:
              if (value is List<int>) {
                data[tag] = IfdValueSShort.list(Int16List.fromList(value));
              } else if (value is num) {
                data[tag] = IfdValueSShort(value.toInt());
              }
              break;
            case IfdValueType.sLong:
              if (value is List<int>) {
                data[tag] = IfdValueSLong.list(Int32List.fromList(value));
              } else if (value is num) {
                data[tag] = IfdValueSLong(value.toInt());
              }
              break;
            case IfdValueType.sRational:
              if (value is List<Rational>) {
                data[tag] = IfdValueSRational.list(value);
              } else if (value is List<int> && value.length == 2) {
                data[tag] = IfdValueSRational(value[0], value[1]);
              } else if (value is Rational) {
                data[tag] = IfdValueSRational.from(value);
              } else if (value is List<List<int>>) {
                data[tag] = IfdValueSRational.list(List<Rational>.generate(
                    value.length,
                    (index) => Rational(value[index][0], value[index][1])));
              }
              break;
            case IfdValueType.single:
              if (value is List<double>) {
                data[tag] = IfdValueSingle.list(Float32List.fromList(value));
              } else if (value is num) {
                data[tag] = IfdValueSingle(value.toDouble());
              }
              break;
            case IfdValueType.double:
              if (value is List<double>) {
                data[tag] = IfdValueDouble.list(Float64List.fromList(value));
              } else if (value is num) {
                data[tag] = IfdValueDouble(value.toDouble());
              }
              break;
            case IfdValueType.ifd:
              if (value is num) {
                data[tag] = IfdValueIfd(value.toInt());
              }
              break;
            case IfdValueType.none:
              break;
          }
        }
      }
    }
  }

  bool get hasUserComment => data.containsKey(0x9286);
  String? get userComment =>
      utf8.decode(data[0x9286]?.toData() ?? [], allowMalformed: true);
  set userComment(String? value) {
    if (value == null) {
      data.remove(0x9286);
    } else {
      data[0x9286] = IfdValueUndefined.list(value.codeUnits);
    }
  }

  bool get hasImageDescription => data.containsKey(0x010e);
  String? get imageDescription => data[0x010e]?.toString();
  set imageDescription(String? value) {
    if (value == null) {
      data.remove(0x010e);
    } else {
      data[0x010e] = IfdValueAscii(value);
    }
  }

  bool get hasMake => data.containsKey(0x010f);
  String? get make => data[0x010f]?.toString();
  set make(String? value) {
    if (value == null) {
      data.remove(0x010f);
    } else {
      data[0x010f] = IfdValueAscii(value);
    }
  }

  bool get hasModel => data.containsKey(0x0110);
  String? get model => data[0x0110]?.toString();
  set model(String? value) {
    if (value == null) {
      data.remove(0x0110);
    } else {
      data[0x0110] = IfdValueAscii(value);
    }
  }

  bool get hasOrientation => data.containsKey(0x0112);
  int? get orientation => data[0x0112]?.toInt();
  set orientation(int? value) {
    if (value == null) {
      data.remove(0x0112);
    } else {
      data[0x0112] = IfdValueShort(value);
    }
  }

  bool _setRational(int tag, Object? value) {
    if (value is Rational) {
      data[tag] = IfdValueRational.from(value);
      return true;
    } else if (value is List<int>) {
      if (value.length == 2) {
        data[tag] = IfdValueRational.from(Rational(value[0], value[1]));
        return true;
      }
    }
    return false;
  }

  bool get hasXResolution => data.containsKey(0x011a);
  Rational? get xResolution => data[0x011a]?.toRational();
  set xResolution(Object? value) {
    if (!_setRational(0x011a, value)) {
      data.remove(0x011a);
    }
  }

  bool get hasYResolution => data.containsKey(0x011b);
  Rational? get yResolution => data[0x011b]?.toRational();
  set yResolution(Object? value) {
    if (!_setRational(0x011b, value)) {
      data.remove(0x011b);
    }
  }

  bool get hasResolutionUnit => data.containsKey(0x0128);
  int? get resolutionUnit => data[0x0128]?.toInt();
  set resolutionUnit(int? value) {
    if (value == null) {
      data.remove(0x0128);
    } else {
      data[0x0128] = IfdValueShort(value);
    }
  }

  bool get hasImageWidth => data.containsKey(0x0100);
  int? get imageWidth => data[0x0100]?.toInt();
  set imageWidth(int? value) {
    if (value == null) {
      data.remove(0x0100);
    } else {
      data[0x0100] = IfdValueShort(value);
    }
  }

  bool get hasImageHeight => data.containsKey(0x0101);
  int? get imageHeight => data[0x0101]?.toInt();
  set imageHeight(int? value) {
    if (value == null) {
      data.remove(0x0101);
    } else {
      data[0x0101] = IfdValueShort(value);
    }
  }

  bool get hasSoftware => data.containsKey(0x0131);
  String? get software => data[0x0131]?.toString();
  set software(String? value) {
    if (value == null) {
      data.remove(0x0131);
    } else {
      data[0x0131] = IfdValueAscii(value);
    }
  }

  bool get hasCopyright => data.containsKey(0x8298);
  String? get copyright => data[0x8298]?.toString();
  set copyright(String? value) {
    if (value == null) {
      data.remove(0x8298);
    } else {
      data[0x8298] = IfdValueAscii(value);
    }
  }

  bool get hasGPSLatitudeRef => data.containsKey(0x0001);
  String? get gpsLatitudeRef => data[0x0001]?.toString();
  set gpsLatitudeRef(String? value) {
    if (value == null) {
      data.remove(0x0001);
    } else {
      data[0x0001] = IfdValueAscii(value);
    }
  }

  bool get hasGPSLatitude => data.containsKey(0x0002);

  /// The latitude in decimal degrees. It has no sign, [gpsLatitudeRef] is the
  /// hemisphere. Use [setGpsLocation] to store a signed location.
  double? get gpsLatitude => _getCoordinate(0x0002);
  set gpsLatitude(double? value) => _setCoordinate(0x0002, value);

  bool get hasGPSLongitudeRef => data.containsKey(0x0003);
  String? get gpsLongitudeRef => data[0x0003]?.toString();
  set gpsLongitudeRef(String? value) {
    if (value == null) {
      data.remove(0x0003);
    } else {
      data[0x0003] = IfdValueAscii(value);
    }
  }

  bool get hasGPSLongitude => data.containsKey(0x0004);

  /// The longitude in decimal degrees. It has no sign, [gpsLongitudeRef] is the
  /// hemisphere. Use [setGpsLocation] to store a signed location.
  double? get gpsLongitude => _getCoordinate(0x0004);
  set gpsLongitude(double? value) => _setCoordinate(0x0004, value);

  /// Reads a coordinate stored as degrees, minutes and seconds. A single value
  /// is in degrees.
  double? _getCoordinate(int tag) {
    final value = data[tag];
    if (value == null) {
      return null;
    }
    var degrees = value.toDouble();
    if (value.length > 1) {
      degrees += value.toDouble(1) / 60;
    }
    if (value.length > 2) {
      degrees += value.toDouble(2) / 3600;
    }
    return degrees;
  }

  void _setCoordinate(int tag, double? value) {
    if (value == null) {
      data.remove(tag);
    } else if (value >= 0 && value <= 180) {
      // EXIF wants three rationals: degrees, minutes and seconds.
      const second = 10000000;
      final units = (value * 3600 * second).round();
      data[tag] = IfdValueRational.list([
        Rational(units ~/ (3600 * second), 1),
        Rational(units ~/ (60 * second) % 60, 1),
        Rational(units % (60 * second), second),
      ]);
    } else {
      // A rational has no sign, so keep the value as it is.
      data[tag] = IfdValueDouble(value);
    }
  }

  /// Stores signed [latitude] and [longitude] in decimal degrees as absolute
  /// values and hemisphere tags. Negative values mean south and west. Call
  /// this on the GPS directory.
  void setGpsLocation({
    required double latitude,
    required double longitude,
  }) {
    gpsLatitude = latitude.abs();
    gpsLongitude = longitude.abs();
    gpsLatitudeRef = latitude < 0.0 ? 'S' : 'N';
    gpsLongitudeRef = longitude < 0.0 ? 'W' : 'E';
  }

  bool get hasGPSDate => data.containsKey(0x001D);
  String? get gpsDate => data[0x001D]?.toString();
  set gpsDate(String? value) {
    if (value == null) {
      data.remove(0x001D);
    } else {
      data[0x001D] = IfdValueAscii(value);
    }
  }
}
