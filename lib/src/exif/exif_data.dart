import 'dart:math' show min;
import 'dart:typed_data';

import '../util/image_exception.dart';
import '../util/input_buffer.dart';
import '../util/output_buffer.dart';
import 'exif_tag.dart';
import 'ifd_container.dart';
import 'ifd_directory.dart';
import 'ifd_value.dart';

/// Stores EXIF data for an Image.
class ExifData extends IfdContainer {
  Uint8List? thumbnailData;

  ExifData() : super();

  ExifData.from(ExifData? other) : super.from(other) {
    final otherThumbnail = other?.thumbnailData;
    if (otherThumbnail != null) {
      thumbnailData = Uint8List.fromList(otherThumbnail);
    }
  }

  ExifData.fromInputBuffer(InputBuffer input) : super() {
    read(input);
  }

  /// Copies all directories, nested tags and the embedded thumbnail into a new
  /// [ExifData] object.
  ExifData clone() => ExifData.from(this);

  /// Checks top-level directories for the numeric [tag]. Check [gpsIfd] or
  /// [exifIfd] directly for tags in those subdirectories.
  bool hasTag(int tag) {
    for (final directory in directories.values) {
      if (directory.containsKey(tag)) {
        return true;
      }
    }
    return false;
  }

  IfdDirectory get imageIfd => this['ifd0'];

  IfdDirectory get thumbnailIfd => this['ifd1'];

  IfdDirectory get exifIfd => this['ifd0'].sub['exif'];

  IfdDirectory get gpsIfd => this['ifd0'].sub['gps'];

  IfdDirectory get interopIfd => this['ifd0'].sub['interop'];

  /// Returns the first value of [tag] in the top-level directories, or null.
  /// Use `exifIfd[tag]` or `gpsIfd[tag]` for nested tags.
  IfdValue? getTag(int tag) {
    for (final directory in directories.values) {
      if (directory.containsKey(tag)) {
        return directory[tag];
      }
    }
    return null;
  }

  /// Looks up the standard image tag name for [tag]. Returns `<unknown>` for
  /// an unrecognized ID, regardless of the tags stored in this image.
  String getTagName(int tag) {
    if (!exifImageTags.containsKey(tag)) {
      return '<unknown>';
    }
    return exifImageTags[tag]!.name;
  }

  @override
  String toString() {
    final s = StringBuffer();
    for (final name in directories.keys) {
      s.write('$name\n');
      final directory = directories[name]!;
      for (final tag in directory.keys) {
        final value = directory[tag];
        if (value == null) {
          s.write('\t${getTagName(tag)}\n');
        } else {
          s.write('\t${getTagName(tag)}: $value\n');
        }
      }
      for (final subName in directory.sub.keys) {
        s.write('$subName\n');
        final subDirectory = directory.sub[subName];
        for (final tag in subDirectory.keys) {
          final value = subDirectory[tag];
          if (value == null) {
            s.write('\t${getTagName(tag)}\n');
          } else {
            s.write('\t${getTagName(tag)}: $value\n');
          }
        }
      }
    }
    return s.toString();
  }

  /// Returns the TIFF header size plus the size of the primary directory and
  /// its subdirectories, in bytes. Other directories and thumbnail bytes are
  /// excluded.
  int getDataSize() => 8 + (directories['ifd0']?.getDataSize() ?? 0);

  /// Appends a big-endian TIFF header, directories and available thumbnail to
  /// [out]. Updates thumbnail offset and length tags to match the payload.
  void write(OutputBuffer out) {
    final saveEndian = out.bigEndian;

    out
      ..bigEndian = true
      // Tiff header
      ..writeUint16(0x4d4d) // big endian
      ..writeUint16(0x002a)
      ..writeUint32(8); // offset to first ifd block

    if (directories['ifd0'] == null) {
      directories['ifd0'] = IfdDirectory();
    }

    // Normalize the IFD1 thumbnail tags. JPEGInterchangeFormat (0x0201) is an
    // offset-to-data tag, so it must only be written when we actually have the
    // thumbnail payload to place at that offset; otherwise the offset/length
    // tags would be dangling pointers. The offset value is patched in once the
    // layout is known (below).
    final thumbnailIfd = directories['ifd1'];
    final thumbnail = thumbnailData;
    final hasThumbnail =
        thumbnail != null && thumbnail.isNotEmpty && thumbnailIfd != null;
    if (hasThumbnail) {
      thumbnailIfd[0x0201] = IfdValueLong(0);
      thumbnailIfd[0x0202] = IfdValueLong(thumbnail.length);
    } else if (thumbnailIfd != null) {
      thumbnailIfd.data.remove(0x0201);
      thumbnailIfd.data.remove(0x0202);
    }

    // Ensure deterministic ordering: IFD0 must be written first. Use an
    // explicit list of directory names so offsets and next-pointer values
    // are calculated consistently regardless of map insertion order.
    final dirNames = <String>['ifd0'];
    for (final k in directories.keys) {
      if (k != 'ifd0') {
        dirNames.add(k);
      }
    }

    var dataOffset = 8; // offset to first ifd block, from start of tiff header
    final offsets = <String, int>{};

    for (final name in dirNames) {
      final ifd = directories[name]!;
      offsets[name] = dataOffset;

      if (ifd.sub.containsKey('exif')) {
        ifd[0x8769] = IfdValueLong(0);
      } else {
        ifd.data.remove(0x8769);
      }

      if (ifd.sub.containsKey('interop')) {
        ifd[0xA005] = IfdValueLong(0);
      } else {
        ifd.data.remove(0xA005);
      }

      if (ifd.sub.containsKey('gps')) {
        ifd[0x8825] = IfdValueLong(0);
      } else {
        ifd.data.remove(0x8825);
      }

      // ifd block size
      dataOffset += 2 + (12 * ifd.values.length) + 4;

      // storage for large tag values
      for (final value in ifd.values) {
        final dataSize = value.dataSize;
        if (dataSize > 4) {
          dataOffset += dataSize;
        }
      }

      // storage for sub-ifd blocks
      for (final subName in ifd.sub.keys) {
        final subIfd = ifd.sub[subName];
        offsets['$name.$subName'] = dataOffset;
        int subSize = 2 + (12 * subIfd.values.length) + 4;
        for (final value in subIfd.values) {
          final dataSize = value.dataSize;
          if (dataSize > 4) {
            subSize += dataSize;
          }
        }
        dataOffset += subSize;
      }
    }

    // The thumbnail payload is laid out after all IFD structures and their
    // data. Record its offset (relative to the TIFF header) and patch it into
    // the JPEGInterchangeFormat tag so it points at the bytes appended below.
    var thumbnailOffset = 0;
    if (hasThumbnail) {
      thumbnailOffset = dataOffset;
      thumbnailIfd[0x0201]!.setInt(thumbnailOffset);
      dataOffset += thumbnail.length;
    }

    final numIfd = dirNames.length;
    for (int i = 0; i < numIfd; ++i) {
      final name = dirNames[i];
      final ifd = directories[name]!;

      if (ifd.sub.containsKey('exif')) {
        ifd[0x8769]!.setInt(offsets['$name.exif']!);
      }

      if (ifd.sub.containsKey('interop')) {
        ifd[0xA005]!.setInt(offsets['$name.interop']!);
      }

      if (ifd.sub.containsKey('gps')) {
        ifd[0x8825]!.setInt(offsets['$name.gps']!);
      }

      final ifdOffset = offsets[name]!;
      final dataOffset = ifdOffset + 2 + (12 * ifd.values.length) + 4;

      _writeDirectory(out, ifd, dataOffset);

      if (i == numIfd - 1) {
        out.writeUint32(0);
      } else {
        final nextName = dirNames[i + 1];
        out.writeUint32(offsets[nextName]!);
      }

      _writeDirectoryLargeValues(out, ifd);

      for (final subName in ifd.sub.keys) {
        final subIfd = ifd.sub[subName];
        final subOffset = offsets['$name.$subName']!;
        final dataOffset = subOffset + 2 + (12 * subIfd.values.length) + 4;
        _writeDirectory(out, subIfd, dataOffset);
        // Every IFD ends with the offset of the next one; sub-IFDs have none.
        out.writeUint32(0);
        _writeDirectoryLargeValues(out, subIfd);
      }
    }

    // Append the thumbnail payload at the offset recorded in the 0x0201 tag.
    if (hasThumbnail) {
      out.writeBytes(thumbnail);
    }

    out.bigEndian = saveEndian;
  }

  int _writeDirectory(OutputBuffer out, IfdDirectory ifd, int dataOffset) {
    out.writeUint16(ifd.keys.length);
    final stripOffsetTag = exifTagNameToID['StripOffsets'];
    for (final tag in ifd.keys) {
      final value = ifd[tag]!;

      // Special-case StripOffsets, used by TIFF, that if it points to
      // Undefined value type, then its storing the image data and should
      // be translated to the StripOffsets long type.
      final tagType =
          tag == stripOffsetTag && value.type == IfdValueType.undefined
              ? IfdValueType.long
              : value.type;

      final tagLength =
          tag == stripOffsetTag && value.type == IfdValueType.undefined
              ? 1
              : value.length;

      out
        ..writeUint16(tag)
        ..writeUint16(tagType.index)
        ..writeUint32(tagLength);

      var size = value.dataSize;
      if (size <= 4) {
        value.write(out);
        while (size < 4) {
          out.writeByte(0);
          size++;
        }
      } else {
        out.writeUint32(dataOffset);
        dataOffset += size;
      }
    }
    return dataOffset;
  }

  void _writeDirectoryLargeValues(OutputBuffer out, IfdDirectory ifd) {
    for (final value in ifd.values) {
      final size = value.dataSize;
      if (size > 4) {
        value.write(out);
      }
    }
  }

  // Limits that protect against malformed data: the number of IFDs read, and
  // the total size of the entries and their values. They can overlap in the
  // data, so the size is also limited by that of the data.
  static const _maxIfds = 64;
  static const _maxValueBytes = 16 * 1024 * 1024;
  int _remainingBytes = 0;

  /// Parses directories and thumbnail data starting at the TIFF header in
  /// [block]. Advances the input and may skip malformed entries. Inspect the
  /// resulting directories for the tags you need. The current implementation
  /// returns false even after reading valid tags.
  bool read(InputBuffer block) {
    final saveEndian = block.bigEndian;
    block.bigEndian = true;

    final blockOffset = block.offset;

    // Tiff header
    final endian = block.readUint16();
    if (endian == 0x4949) {
      // II
      block.bigEndian = false;
      if (block.readUint16() != 0x002a) {
        block.bigEndian = saveEndian;
        return false;
      }
    } else if (endian == 0x4d4d) {
      // MM
      block.bigEndian = true;
      if (block.readUint16() != 0x002a) {
        block.bigEndian = saveEndian;
        return false;
      }
    } else {
      return false;
    }

    int ifdOffset = block.readUint32();
    _remainingBytes = min(_maxValueBytes, 2 * (block.end - blockOffset) + 1024);

    // IFD blocks. Malformed data can make the chain of IFDs loop, so each
    // IFD is read once, and the number of them is limited.
    var index = 0;
    final visited = <int>{};
    while (ifdOffset > 0 && index < _maxIfds && visited.add(ifdOffset)) {
      try {
        block.offset = blockOffset + ifdOffset;
        if (block.length < 2) {
          break;
        }

        final directory = IfdDirectory();
        final numEntries = block.readUint16();
        // Each IFD entry is 12 bytes; if the buffer can't hold them all the
        // data is corrupt, so stop rather than reading past the buffer end.
        if (numEntries * 12 > block.length) {
          break;
        }
        final dir = List<_ExifEntry>.generate(
            numEntries, (i) => _readEntry(block, blockOffset));

        for (final entry in dir) {
          if (entry.value != null) {
            directory[entry.tag] = entry.value!;
          }
        }
        directories['ifd$index'] = directory;
        index++;

        ifdOffset = block.readUint32();
      } catch (e) {
        // Malformed IFD; stop reading further directories.
        break;
      }
    }

    const subTags = {
      0x8769: 'exif',
      0xA005: 'interop',
      0x8825: 'gps',
    };

    for (final d in directories.values) {
      for (final dt in subTags.keys) {
        if (d.containsKey(dt)) {
          try {
            // ExifOffset
            final ifdOffset = d[dt]!.toInt();
            block.offset = blockOffset + ifdOffset;
            final directory = IfdDirectory();
            final numEntries = block.readUint16();
            if (numEntries * 12 > block.length) {
              continue;
            }
            final dir = List<_ExifEntry>.generate(
                numEntries, (i) => _readEntry(block, blockOffset));

            for (final entry in dir) {
              if (entry.value != null) {
                directory[entry.tag] = entry.value!;
              }
            }
            d.sub[subTags[dt]!] = directory;
          } catch (e) {
            // Malformed sub-IFD (e.g., GPS), skip it
            // Optionally log or collect error info here
            continue;
          }
        }
      }
    }

    // Capture the embedded IFD1 thumbnail payload, if present. The
    // JPEGInterchangeFormat (0x0201) tag holds an offset (relative to the TIFF
    // header) to the thumbnail JPEG bytes, and JPEGInterchangeFormatLength
    // (0x0202) holds its length.
    thumbnailData = null;
    final thumbnailIfd = directories['ifd1'];
    if (thumbnailIfd != null &&
        thumbnailIfd.containsKey(0x0201) &&
        thumbnailIfd.containsKey(0x0202)) {
      final thumbnailOffset = thumbnailIfd[0x0201]!.toInt();
      final thumbnailLength = thumbnailIfd[0x0202]!.toInt();
      final start = blockOffset + thumbnailOffset;
      if (thumbnailLength > 0 &&
          start >= blockOffset &&
          start + thumbnailLength <= block.end) {
        final saveOffset = block.offset;
        block.offset = start;
        thumbnailData = block.readBytes(thumbnailLength).toUint8List();
        block.offset = saveOffset;
      }
    }

    block.bigEndian = saveEndian;
    return false;
  }

  _ExifEntry _readEntry(InputBuffer block, int blockOffset) {
    _remainingBytes -= 12;
    if (_remainingBytes < 0) {
      throw ImageException('EXIF entries share too much data');
    }
    final tag = block.readUint16();
    final format = block.readUint16();
    final count = block.readUint32();

    final entry = _ExifEntry(tag, null);

    if (format >= IfdValueType.values.length) {
      return entry;
    }

    final f = IfdValueType.values[format];
    final fsize = ifdValueTypeSize[format];
    final size = count * fsize;

    final endOffset = block.offset + 4;

    if (size > _remainingBytes) {
      block.offset = endOffset;
      return entry;
    }

    if (size > 4) {
      final fieldOffset = block.readUint32();
      block.offset = fieldOffset + blockOffset;
    }

    if (block.offset + size > block.end) {
      return entry;
    }

    final data = block.readBytes(size);
    _remainingBytes -= size;

    switch (f) {
      case IfdValueType.none:
        break;
      case IfdValueType.sByte:
        entry.value = IfdValueSByte.data(data, count);
        break;
      case IfdValueType.byte:
        entry.value = IfdByteValue.data(data, count);
        break;
      case IfdValueType.undefined:
        entry.value = IfdValueUndefined.data(data, count);
        break;
      case IfdValueType.ascii:
        entry.value = IfdValueAscii.data(data, count);
        break;
      case IfdValueType.short:
        entry.value = IfdValueShort.data(data, count);
        break;
      case IfdValueType.long:
        entry.value = IfdValueLong.data(data, count);
        break;
      case IfdValueType.rational:
        entry.value = IfdValueRational.data(data, count);
        break;
      case IfdValueType.sRational:
        entry.value = IfdValueSRational.data(data, count);
        break;
      case IfdValueType.sShort:
        entry.value = IfdValueSShort.data(data, count);
        break;
      case IfdValueType.sLong:
        entry.value = IfdValueSLong.data(data, count);
        break;
      case IfdValueType.single:
        entry.value = IfdValueSingle.data(data, count);
        break;
      case IfdValueType.double:
        entry.value = IfdValueDouble.data(data, count);
        break;
      case IfdValueType.ifd:
        if (count == 1) {
          entry.value = IfdValueIfd.data(data);
        }
        break;
    }

    block.offset = endOffset;

    return entry;
  }
}

class _ExifEntry {
  int tag;
  IfdValue? value;
  _ExifEntry(this.tag, this.value);
}
