import 'dart:io';
import 'dart:math' show max, min;
import 'dart:typed_data';

import 'package:image/image.dart';
import 'package:test/test.dart';

import '../_test_util.dart';

class _TiffTagSpec {
  final int tag;
  final int type;
  final int count;
  final Uint8List Function(List<int> blobOffsets) value;

  _TiffTagSpec(this.tag, this.type, this.count, this.value);

  _TiffTagSpec.fixed(this.tag, this.type, this.count, Uint8List value)
      : value = ((_) => value);
}

class _JpegTiffOptions {
  final int width;
  final int height;
  final int photometric;
  final int samplesPerPixel;
  final List<Uint8List> chunks;
  final Uint8List? jpegTables;
  final int? rowsPerStrip;
  final int? tileWidth;
  final int? tileHeight;
  final int? planarConfiguration;
  final List<_TiffTagSpec> extraTags;

  _JpegTiffOptions({
    required this.width,
    required this.height,
    required this.photometric,
    required this.samplesPerPixel,
    required this.chunks,
    this.jpegTables,
    this.rowsPerStrip,
    this.tileWidth,
    this.tileHeight,
    this.planarConfiguration,
    this.extraTags = const [],
  });
}

int _tiffTypeSize(int type) {
  switch (type) {
    case 3:
      return 2;
    case 4:
      return 4;
    default:
      return 1;
  }
}

Uint8List _uint16Bytes(List<int> values) {
  final bytes = Uint8List(values.length * 2);
  final view = ByteData.view(bytes.buffer);
  for (var i = 0; i < values.length; ++i) {
    view.setUint16(i * 2, values[i], Endian.little);
  }
  return bytes;
}

Uint8List _uint32Bytes(List<int> values) {
  final bytes = Uint8List(values.length * 4);
  final view = ByteData.view(bytes.buffer);
  for (var i = 0; i < values.length; ++i) {
    view.setUint32(i * 4, values[i], Endian.little);
  }
  return bytes;
}

Uint8List _concatBytes(List<Uint8List> parts) {
  var length = 0;
  for (final part in parts) {
    length += part.length;
  }
  final result = Uint8List(length);
  var offset = 0;
  for (final part in parts) {
    result.setRange(offset, offset + part.length, part);
    offset += part.length;
  }
  return result;
}

Uint8List _buildTiff(List<_TiffTagSpec> tags, List<Uint8List> blobs) {
  final sorted = [...tags]..sort((a, b) => a.tag.compareTo(b.tag));
  const ifdOffset = 8;
  final extraOffset = ifdOffset + 2 + sorted.length * 12 + 4;

  var extraSize = 0;
  final placements = sorted.map((tag) {
    final size = _tiffTypeSize(tag.type) * tag.count;
    if (size <= 4) {
      return -1;
    }
    final offset = extraSize;
    extraSize += (size + 1) & ~1;
    return offset;
  }).toList();

  final blobOffsets = <int>[];
  var cursor = extraOffset + extraSize;
  for (final blob in blobs) {
    blobOffsets.add(cursor);
    cursor += blob.length;
    if ((cursor & 1) != 0) {
      cursor++;
    }
  }

  final out = Uint8List(cursor);
  final view = ByteData.view(out.buffer)
    ..setUint16(2, 42, Endian.little)
    ..setUint32(4, ifdOffset, Endian.little)
    ..setUint16(ifdOffset, sorted.length, Endian.little);
  out[0] = 0x49;
  out[1] = 0x49;

  for (var i = 0; i < sorted.length; ++i) {
    final tag = sorted[i];
    final raw = tag.value(blobOffsets);
    if (raw.length != _tiffTypeSize(tag.type) * tag.count) {
      throw StateError('Unexpected value size for TIFF tag ${tag.tag}');
    }
    final entryOffset = ifdOffset + 2 + i * 12;
    view
      ..setUint16(entryOffset, tag.tag, Endian.little)
      ..setUint16(entryOffset + 2, tag.type, Endian.little)
      ..setUint32(entryOffset + 4, tag.count, Endian.little);
    final extra = placements[i];
    if (extra < 0) {
      out.setRange(entryOffset + 8, entryOffset + 8 + raw.length, raw);
    } else {
      view.setUint32(entryOffset + 8, extraOffset + extra, Endian.little);
      out.setRange(extraOffset + extra, extraOffset + extra + raw.length, raw);
    }
  }

  for (var i = 0; i < blobs.length; ++i) {
    out.setRange(blobOffsets[i], blobOffsets[i] + blobs[i].length, blobs[i]);
  }
  return out;
}

Uint8List _buildJpegTiff(_JpegTiffOptions opt) {
  final tiled = opt.tileWidth != null && opt.tileHeight != null;
  final tags = <_TiffTagSpec>[
    _TiffTagSpec.fixed(256, 4, 1, _uint32Bytes([opt.width])),
    _TiffTagSpec.fixed(257, 4, 1, _uint32Bytes([opt.height])),
    _TiffTagSpec.fixed(258, 3, opt.samplesPerPixel,
        _uint16Bytes(List<int>.filled(opt.samplesPerPixel, 8))),
    _TiffTagSpec.fixed(259, 3, 1, _uint16Bytes([TiffCompression.jpeg])),
    _TiffTagSpec.fixed(262, 3, 1, _uint16Bytes([opt.photometric])),
    _TiffTagSpec.fixed(277, 3, 1, _uint16Bytes([opt.samplesPerPixel])),
    _TiffTagSpec.fixed(284, 3, 1, _uint16Bytes([opt.planarConfiguration ?? 1])),
    ...opt.extraTags,
  ];

  if (tiled) {
    tags.addAll([
      _TiffTagSpec(324, 4, opt.chunks.length, _uint32Bytes),
      _TiffTagSpec.fixed(322, 4, 1, _uint32Bytes([opt.tileWidth!])),
      _TiffTagSpec.fixed(323, 4, 1, _uint32Bytes([opt.tileHeight!])),
      _TiffTagSpec(
          325,
          4,
          opt.chunks.length,
          (_) =>
              _uint32Bytes(opt.chunks.map((chunk) => chunk.length).toList())),
    ]);
  } else {
    final rowsPerStrip = opt.rowsPerStrip ?? opt.height;
    tags.addAll([
      _TiffTagSpec(273, 4, opt.chunks.length, _uint32Bytes),
      _TiffTagSpec.fixed(278, 4, 1, _uint32Bytes([rowsPerStrip])),
      _TiffTagSpec(
          279,
          4,
          opt.chunks.length,
          (_) =>
              _uint32Bytes(opt.chunks.map((chunk) => chunk.length).toList())),
    ]);
  }

  final jpegTables = opt.jpegTables;
  if (jpegTables != null) {
    tags.add(_TiffTagSpec.fixed(0x015b, 7, jpegTables.length, jpegTables));
  }

  return _buildTiff(tags, opt.chunks);
}

({Uint8List tables, Uint8List body}) _splitJpegTables(Uint8List jpeg) {
  final soi = Uint8List.fromList([0xff, 0xd8]);
  final eoi = Uint8List.fromList([0xff, 0xd9]);
  final tables = <Uint8List>[soi];
  final body = <Uint8List>[soi];

  var pos = 2;
  while (pos + 1 < jpeg.length) {
    var markerPos = pos + 1;
    while (markerPos < jpeg.length && jpeg[markerPos] == 0xff) {
      markerPos++;
    }
    final marker = jpeg[markerPos];
    if (marker == 0xda || marker == 0xd9) {
      body.add(Uint8List.sublistView(jpeg, pos));
      break;
    }
    final length = (jpeg[markerPos + 1] << 8) | jpeg[markerPos + 2];
    final end = markerPos + 1 + length;
    final segment = Uint8List.sublistView(jpeg, pos, end);
    if (marker == 0xdb || marker == 0xc4 || marker == 0xdd) {
      tables.add(segment);
    } else {
      body.add(segment);
    }
    pos = end;
  }

  tables.add(eoi);
  return (tables: _concatBytes(tables), body: _concatBytes(body));
}

// The index of the first [marker] segment in [jpeg].
int _findMarker(Uint8List jpeg, int marker) {
  for (var i = 0; i + 1 < jpeg.length; ++i) {
    if (jpeg[i] == 0xff && jpeg[i + 1] == marker) {
      return i;
    }
  }
  throw StateError('JPEG marker ${marker.toRadixString(16)} not found');
}

// Inserts an Adobe APP14 marker with color [transform] after the SOI.
Uint8List _withAdobe(Uint8List jpeg, int transform) => _concatBytes([
      Uint8List.sublistView(jpeg, 0, 2),
      Uint8List.fromList([
        0xff, 0xee, 0, 14, //
        0x41, 0x64, 0x6f, 0x62, 0x65, 0, // 'Adobe\0'
        100, 0, 0, 0, 0, transform,
      ]),
      Uint8List.sublistView(jpeg, 2),
    ]);

// Removes the JFIF APP0 marker that follows the SOI.
Uint8List _withoutJfif(Uint8List jpeg) {
  expect(jpeg[2] == 0xff && jpeg[3] == 0xe0, isTrue);
  final end = 4 + ((jpeg[4] << 8) | jpeg[5]);
  return _concatBytes(
      [Uint8List.sublistView(jpeg, 0, 2), Uint8List.sublistView(jpeg, end)]);
}

// Sets the component identifiers of the frame and scan of [jpeg] to
// 0, 1, 2, ...
Uint8List _withIndexComponentIds(Uint8List jpeg) {
  final out = Uint8List.fromList(jpeg);
  final sof = _findMarker(out, 0xc0);
  for (var k = 0; k < out[sof + 9]; ++k) {
    out[sof + 10 + 3 * k] = k;
  }
  final sos = _findMarker(out, 0xda);
  for (var k = 0; k < out[sos + 4]; ++k) {
    out[sos + 5 + 2 * k] = k;
  }
  return out;
}

// The strips of the first image of TIFF [bytes], and its JPEGTables.
({List<Uint8List> strips, Uint8List? tables, TiffImage info}) _tiffStrips(
    Uint8List bytes) {
  final info = TiffDecoder().startDecode(bytes)!.images[0];
  final strips = <Uint8List>[
    for (var i = 0; i < info.tileOffsets!.length; ++i)
      Uint8List.sublistView(bytes, info.tileOffsets![i],
          info.tileOffsets![i] + info.tileByteCounts![i]),
  ];
  return (
    strips: strips,
    tables: info.tags[0x015b]?.read()?.toData(),
    info: info
  );
}

Image _testImage(int width, int height) {
  final image = Image(width: width, height: height);
  for (final p in image) {
    p.setRgb(
      (p.x * 255 / max(1, width - 1)).round(),
      (p.y * 255 / max(1, height - 1)).round(),
      (p.x * 7 + p.y * 13) & 0xff,
    );
  }
  return image;
}

Image _cropImage(Image source, int x0, int y0, int width, int height) {
  final result = Image(width: width, height: height);
  for (var y = 0; y < height; ++y) {
    for (var x = 0; x < width; ++x) {
      final p = source.getPixel(x0 + x, y0 + y);
      result.setPixelRgb(x, y, p.r, p.g, p.b);
    }
  }
  return result;
}

void _copyRegion(
    Image source, Image dest, int x0, int y0, int width, int height) {
  for (var y = 0; y < height; ++y) {
    for (var x = 0; x < width; ++x) {
      final p = source.getPixel(x, y);
      dest.setPixelRgb(x0 + x, y0 + y, p.r, p.g, p.b);
    }
  }
}

void main() {
  group('Format', () {
    group('TIFF JPEG compression', () {
      // Decodes JPEGTables RGB, grayscale, CMYK and planar TIFF fixtures.
      test('fixtures', () {
        const fixtures = [
          (
            tif: 'jpeg_tables.tif',
            png: 'jpeg_tables.png',
            photometric: TiffPhotometricType.rgb,
            planarConfiguration: 1,
            numChannels: 3,
          ),
          (
            tif: 'jpeg_tables_gray.tif',
            png: 'jpeg_tables_gray.png',
            photometric: TiffPhotometricType.blackIsZero,
            planarConfiguration: 1,
            numChannels: 1,
          ),
          (
            tif: 'jpeg_tables_cmyk.tif',
            png: 'jpeg_tables_cmyk.png',
            photometric: TiffPhotometricType.cmyk,
            planarConfiguration: 1,
            numChannels: 3,
          ),
          (
            tif: 'jpeg_planar_rgb.tif',
            png: 'jpeg_planar_rgb.png',
            photometric: TiffPhotometricType.rgb,
            planarConfiguration: 2,
            numChannels: 3,
          ),
        ];

        for (final fixture in fixtures) {
          final bytes =
              File('test/_data/tiff/${fixture.tif}').readAsBytesSync();
          final info = TiffDecoder().startDecode(bytes);
          expect(info, isNotNull);
          if (info == null) {
            continue;
          }
          final frame = info.images[0];
          expect(frame.compression, equals(TiffCompression.jpeg));
          expect(frame.photometricType, equals(fixture.photometric));
          expect(
              frame.planarConfiguration, equals(fixture.planarConfiguration));

          final image = decodeTiff(bytes);
          expect(image, isNotNull);
          if (image == null) {
            continue;
          }
          expect(image.numChannels, equals(fixture.numChannels));

          final ref = decodePng(
              File('test/_data/tiff/${fixture.png}').readAsBytesSync());
          expect(ref, isNotNull);
          if (ref == null) {
            continue;
          }
          expectImagesClose(ref, image, tolerance: 2);
        }
      });

      // Decodes RGB strips whose JPEG tables are stored in the JPEGTables tag.
      test('strips with JPEGTables', () {
        const width = 61;
        const height = 47;
        const rowsPerStrip = 24;
        final source = _testImage(width, height);
        final jpegs = <Uint8List>[];
        final expected = Image(width: width, height: height);

        for (var y0 = 0; y0 < height; y0 += rowsPerStrip) {
          final stripHeight = min(rowsPerStrip, height - y0);
          final strip = _cropImage(source, 0, y0, width, stripHeight);
          final jpeg = encodeJpg(
            strip,
            quality: 90,
            chroma: JpegChroma.yuv420,
          );
          final decoded = decodeJpg(jpeg);
          expect(decoded, isNotNull);
          if (decoded == null) {
            continue;
          }
          _copyRegion(decoded, expected, 0, y0, width, stripHeight);
          jpegs.add(jpeg);
        }

        final split = jpegs.map(_splitJpegTables).toList();
        final tables = split[0].tables;

        for (final photometric in [
          TiffPhotometricType.rgb,
          TiffPhotometricType.yCbCr,
        ]) {
          for (final withTables in [true, false]) {
            final tiff = _buildJpegTiff(_JpegTiffOptions(
              width: width,
              height: height,
              photometric: photometric.index,
              samplesPerPixel: 3,
              rowsPerStrip: rowsPerStrip,
              planarConfiguration: 1,
              chunks: withTables ? split.map((s) => s.body).toList() : jpegs,
              jpegTables: withTables ? tables : null,
            ));
            final image = decodeTiff(tiff);
            expect(image, isNotNull);
            if (image == null) {
              continue;
            }
            expect(image.width, equals(width));
            expect(image.height, equals(height));
            expect(image.numChannels, equals(3));
            expectImagesClose(expected, image, tolerance: 0);
          }
        }
      });

      // Decodes a tiled RGB JPEG TIFF, clipping the edge tiles to the image.
      test('tiled with JPEGTables', () {
        const width = 37;
        const height = 29;
        const tileWidth = 16;
        const tileHeight = 16;
        const tilesX = (width + tileWidth - 1) ~/ tileWidth;
        const tilesY = (height + tileHeight - 1) ~/ tileHeight;
        final source = _testImage(width, height);
        final jpegs = <Uint8List>[];
        final expected = Image(width: width, height: height);

        for (var tileY = 0; tileY < tilesY; ++tileY) {
          for (var tileX = 0; tileX < tilesX; ++tileX) {
            final x0 = tileX * tileWidth;
            final y0 = tileY * tileHeight;
            final tile = Image(width: tileWidth, height: tileHeight);
            for (var y = 0; y < tileHeight; ++y) {
              for (var x = 0; x < tileWidth; ++x) {
                if (x0 + x < width && y0 + y < height) {
                  final p = source.getPixel(x0 + x, y0 + y);
                  tile.setPixelRgb(x, y, p.r, p.g, p.b);
                }
              }
            }
            final jpeg = encodeJpg(
              tile,
              quality: 90,
              chroma: JpegChroma.yuv420,
            );
            final decoded = decodeJpg(jpeg);
            expect(decoded, isNotNull);
            if (decoded != null) {
              _copyRegion(
                decoded,
                expected,
                x0,
                y0,
                min(tileWidth, width - x0),
                min(tileHeight, height - y0),
              );
            }
            jpegs.add(jpeg);
          }
        }

        final split = jpegs.map(_splitJpegTables).toList();
        final tiff = _buildJpegTiff(_JpegTiffOptions(
          width: width,
          height: height,
          photometric: TiffPhotometricType.rgb.index,
          samplesPerPixel: 3,
          tileWidth: tileWidth,
          tileHeight: tileHeight,
          chunks: split.map((s) => s.body).toList(),
          jpegTables: split[0].tables,
        ));

        final image = decodeTiff(tiff);
        expect(image, isNotNull);
        if (image == null) {
          return;
        }
        expect(image.width, equals(width));
        expect(image.height, equals(height));
        expect(image.numChannels, equals(3));
        expectImagesClose(expected, image, tolerance: 0);
      });
      // libtiff decodes the samples of a non-YCbCr TIFF as they're stored,
      // unless a JFIF or Adobe marker says they're YCbCr.
      test('RGB photometric with unmarked samples', () {
        const width = 24;
        const height = 16;
        final jpeg = encodeJpg(_testImage(width, height), quality: 90);
        final unmarked = _withoutJfif(jpeg);
        // An Adobe transform of 0 marks the samples as RGB.
        final raw = decodeJpg(_withAdobe(unmarked, 0))!;
        final converted = decodeJpg(jpeg)!;

        Image? decode(Uint8List strip) =>
            decodeTiff(_buildJpegTiff(_JpegTiffOptions(
                width: width,
                height: height,
                photometric: TiffPhotometricType.rgb.index,
                samplesPerPixel: 3,
                chunks: [strip])));

        expectImagesClose(raw, decode(unmarked)!, tolerance: 0);
        expectImagesClose(converted, decode(jpeg)!, tolerance: 0);
        expectImagesClose(converted, decode(_withAdobe(unmarked, 1))!,
            tolerance: 0);
        expect(raw.getPixel(5, 5), isNot(equals(converted.getPixel(5, 5))));
      });

      // CMYK samples are plain ink values whatever the JPEG markers say.
      test('CMYK photometric ignores Adobe and component ids', () {
        final bytes =
            File('test/_data/tiff/jpeg_tables_cmyk.tif').readAsBytesSync();
        final ref = decodePng(
            File('test/_data/tiff/jpeg_tables_cmyk.png').readAsBytesSync())!;
        final tiff = _tiffStrips(bytes);

        for (final patch in [
          (Uint8List s) => _withAdobe(s, 0),
          _withIndexComponentIds,
        ]) {
          final image = decodeTiff(_buildJpegTiff(_JpegTiffOptions(
              width: tiff.info.width,
              height: tiff.info.height,
              photometric: TiffPhotometricType.cmyk.index,
              samplesPerPixel: 4,
              rowsPerStrip: tiff.info.tileHeight,
              chunks: tiff.strips.map(patch).toList(),
              jpegTables: tiff.tables)));
          expect(image, isNotNull);
          expectImagesClose(ref, image!, tolerance: 2);
        }
      });

      // Outside of TIFF, 4 components with ids 0 to 3 and no Adobe marker
      // could be CMYK or RGBA, so they're refused.
      test('JPEG with unmarked 4 components is refused', () {
        final bytes =
            File('test/_data/tiff/jpeg_tables_cmyk.tif').readAsBytesSync();
        final tiff = _tiffStrips(bytes);
        final tables = tiff.tables!;
        final strip = tiff.strips[0];
        final jpeg = _withIndexComponentIds(_concatBytes([
          Uint8List.sublistView(strip, 0, 2),
          Uint8List.sublistView(tables, 2, tables.length - 2),
          Uint8List.sublistView(strip, 2),
        ]));
        expect(() => decodeJpg(jpeg), throwsA(isA<ImageException>()));
      });

      // Separate Y, Cb and Cr planes, with the chroma planes subsampled.
      test('planar YCbCr', () {
        const width = 37;
        const height = 29;
        const sub = 2;
        const cw = (width + sub - 1) ~/ sub;
        const ch = (height + sub - 1) ~/ sub;
        final source = _testImage(width, height);
        final planeSizes = [(width, height), (cw, ch), (cw, ch)];
        final planeJpegs = <Uint8List>[];
        final planes = <Image>[];
        for (var plane = 0; plane < 3; ++plane) {
          final (pw, ph) = planeSizes[plane];
          // A gray image decodes with the plane samples in each channel.
          final gray = Image(width: pw, height: ph);
          for (final p in gray) {
            final s = source.getPixel(
                min(p.x * (plane > 0 ? sub : 1), width - 1),
                min(p.y * (plane > 0 ? sub : 1), height - 1));
            final v = plane == 0
                ? s.r
                : plane == 1
                    ? s.g
                    : s.b;
            p.setRgb(v, v, v);
          }
          final jpeg = encodeJpg(gray, quality: 95);
          planeJpegs.add(jpeg);
          planes.add(decodeJpg(jpeg)!);
        }

        final expected = Image(width: width, height: height);
        for (final p in expected) {
          final l = planes[0].getPixel(p.x, p.y).r;
          final cb = planes[1].getPixel(p.x ~/ sub, p.y ~/ sub).r - 128;
          final cr = planes[2].getPixel(p.x ~/ sub, p.y ~/ sub).r - 128;
          p.setRgb(
              (l + 1.402 * cr).round().clamp(0, 255),
              (l - 0.344136 * cb - 0.714136 * cr).round().clamp(0, 255),
              (l + 1.772 * cb).round().clamp(0, 255));
        }

        final image = decodeTiff(_buildJpegTiff(_JpegTiffOptions(
            width: width,
            height: height,
            photometric: TiffPhotometricType.yCbCr.index,
            samplesPerPixel: 3,
            planarConfiguration: 2,
            chunks: planeJpegs,
            extraTags: [
              _TiffTagSpec.fixed(530, 3, 2, _uint16Bytes([sub, sub])),
            ])));
        expect(image, isNotNull);
        expectImagesClose(expected, image!);
      });

      // A JPEGTables tag without an EOI marker still gives its tables.
      test('JPEGTables without EOI', () {
        const width = 24;
        const height = 16;
        final jpeg = encodeJpg(_testImage(width, height), quality: 90);
        final split = _splitJpegTables(jpeg);
        final tables =
            Uint8List.sublistView(split.tables, 0, split.tables.length - 2);
        final image = decodeTiff(_buildJpegTiff(_JpegTiffOptions(
            width: width,
            height: height,
            photometric: TiffPhotometricType.rgb.index,
            samplesPerPixel: 3,
            chunks: [split.body],
            jpegTables: tables)));
        expect(image, isNotNull);
        expectImagesClose(decodeJpg(jpeg)!, image!, tolerance: 0);
      });
    });
  });
}
