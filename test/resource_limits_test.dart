import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart';
import 'package:image/src/formats/exr/exr_huffman.dart';
import 'package:test/test.dart';

// Small files that would need far more time or memory than their size and
// maxPixels suggest.

Matcher _throwsWith(String message) => throwsA(isA<ImageException>()
    .having((e) => e.message, 'message', contains(message)));

List<int> _le16(int v) => [v & 0xff, v >> 8];
List<int> _le24(int v) => [v & 0xff, (v >> 8) & 0xff, v >> 16];
List<int> _le32(int v) =>
    [v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff];
List<int> _be16(int v) => _le16(v).reversed.toList();
List<int> _be32(int v) => _le32(v).reversed.toList();

List<int> _riff(String tag, List<int> data) => [
      ...ascii.encode(tag),
      ..._le32(data.length),
      ...data,
      if (data.length.isOdd) 0,
    ];

// A lossless image of a single color.
List<int> _vp8l(int size) => _riff('VP8L', [
      0x2f,
      ..._le32((size - 1) | ((size - 1) << 14)),
      ...[0x88, 0x88, 0x08],
      ...List.filled(16, 0),
    ]);

List<int> _pngChunk(String type, List<int> data) {
  final typed = [...ascii.encode(type), ...data];
  return [..._be32(data.length), ...typed, ..._be32(getCrc32(typed))];
}

const _pngSignature = [137, 80, 78, 71, 13, 10, 26, 10];

List<int> _ihdr(int width, int height, {int bits = 8, int colorType = 0}) =>
    _pngChunk(
        'IHDR', [..._be32(width), ..._be32(height), bits, colorType, 0, 0, 0]);

List<int> _idat(List<int> rows) =>
    _pngChunk('IDAT', const ZLibEncoder().encode(rows));

List<int> _fctl(int sequence, int size) => _pngChunk('fcTL', [
      ..._be32(sequence),
      ..._be32(size),
      ..._be32(size),
      ...List.filled(8, 0), // offset
      ...[0, 1, 0, 10, 0, 0],
    ]);

Uint8List _ico(int count, List<int> image, {bool shared = true}) {
  final start = 6 + count * 16;
  return Uint8List.fromList([
    ...[0, 0, 1, 0, ..._le16(count)],
    for (var i = 0; i < count; ++i) ...[
      ...[0, 0, 0, 0, 1, 0, 32, 0],
      ..._le32(image.length),
      ..._le32(start + (shared ? 0 : i * image.length)),
    ],
    for (var i = 0; i < (shared ? 1 : count); ++i) ...image,
  ]);
}

List<int> _exrAttribute(String name, String type, List<int> value) => [
      ...[...ascii.encode(name), 0, ...ascii.encode(type), 0],
      ..._le32(value.length),
      ...value,
    ];

Uint8List _exrHeader(int width, int height, int compression, int numChannels,
        {int? tileSize}) =>
    Uint8List.fromList([
      ..._le32(20000630),
      ...[2, if (tileSize != null) 2 else 0, 0, 0],
      ..._exrAttribute('channels', 'chlist', [
        for (var i = 0; i < numChannels; ++i) ...[
          ...[...ascii.encode(i == 0 ? 'R' : 'x$i'), 0],
          ..._le32(1), // half
          ..._le32(0),
          ..._le32(1), // xSampling
          ..._le32(1), // ySampling
        ],
        0,
      ]),
      ..._exrAttribute('compression', 'compression', [compression]),
      ..._exrAttribute('dataWindow', 'box2i', [
        ...List.filled(8, 0),
        ..._le32(width - 1),
        ..._le32(height - 1),
      ]),
      if (tileSize != null)
        ..._exrAttribute(
            'tiles', 'tiledesc', [..._le32(tileSize), ..._le32(tileSize), 0]),
      0,
    ]);

// A little endian TIFF with the (tag, type, values) of [tags], and [data] after
// the values.
Uint8List _tiff(List<(int, int, List<int>)> tags, List<int> data) {
  final values = <int>[];
  final entries = <int>[];
  final start = 8 + 2 + tags.length * 12 + 4;
  for (final (tag, type, list) in tags) {
    final bytes = [
      for (final v in list) ...(type == 4 ? _le32(v) : [v]),
    ];
    entries.addAll([..._le16(tag), ..._le16(type), ..._le32(list.length)]);
    if (bytes.length > 4) {
      entries.addAll(_le32(start + values.length));
      values.addAll(bytes);
    } else {
      entries.addAll([...bytes, ...List.filled(4 - bytes.length, 0)]);
    }
  }
  return Uint8List.fromList([
    ...[0x49, 0x49, 42, 0, 8, 0, 0, 0],
    ..._le16(tags.length),
    ...entries,
    ...[0, 0, 0, 0],
    ...values,
    ...data,
  ]);
}

Uint8List _psdWithLayer(
        int bottom, int right, List<int> additional, List<int> channelData) =>
    () {
      final extra = [
        ..._be32(0), // mask
        ..._be32(0), // blending ranges
        ...List.filled(4, 0), // name
        ...additional,
      ];
      final layers = [
        ..._be16(1),
        ...List.filled(8, 0), // top, left
        ..._be32(bottom),
        ..._be32(right),
        ..._be16(1), // number of channels
        ..._be16(0),
        ..._be32(channelData.length),
        ...ascii.encode('8BIMnorm'),
        ...[255, 0, 0, 0],
        ..._be32(extra.length),
        ...extra,
        ...channelData,
      ];
      return Uint8List.fromList([
        ...ascii.encode('8BPS'),
        ..._be16(1),
        ...List.filled(6, 0),
        ..._be16(3), // channels
        ..._be32(1),
        ..._be32(1),
        ..._be16(8),
        ..._be16(3), // RGB
        ..._be32(0), // color mode data
        ..._be32(0), // image resources
        ..._be32(layers.length + 4),
        ..._be32(layers.length),
        ...layers,
        ...[0, 0, 1, 2, 3],
      ]);
    }();

void main() {
  group('resource limits', () {
    test('WebP animation followed by a still image', () {
      Uint8List webp(int size, {required bool still}) =>
          Uint8List.fromList(_riff('RIFF', [
            ...ascii.encode('WEBP'),
            ..._riff('VP8X', [2, 0, 0, 0, ..._le24(3), ..._le24(3)]),
            ..._riff('ANIM', List.filled(6, 0)),
            for (var i = 0; i < 2; ++i)
              ..._riff('ANMF', [
                ...List.filled(6, 0), // offset
                ..._le24(size - 1),
                ..._le24(size - 1),
                ...[10, 0, 0, 0],
                ..._vp8l(size),
              ]),
            if (still) ..._vp8l(1),
          ]));
      final decoder = WebPDecoder()..maxPixels = 100;
      expect(() => decoder.decode(webp(200, still: true)), _throwsImage);
      expect(
          () => decoder.decode(webp(200, still: true), frame: 0), _throwsImage);
      for (final still in [false, true]) {
        final image = decoder.decode(webp(4, still: still))!;
        expect((image.width, image.numFrames), equals((4, 2)));
      }
    });

    test('PNG with two IHDR chunks', () {
      final png = Uint8List.fromList([
        ..._pngSignature,
        ..._ihdr(100, 100),
        ..._pngChunk('acTL', [..._be32(2), ..._be32(0)]),
        ..._fctl(0, 100),
        ..._fctl(1, 100),
        ..._ihdr(1, 1),
        ..._idat([0, 0]),
        ..._pngChunk('IEND', []),
      ]);
      expect(() => decodePng(png), _throwsWith('IHDR'));
    });

    test('PNG animation frames share the metadata', () {
      final png = Uint8List.fromList([
        ..._pngSignature,
        ..._ihdr(2, 2),
        ..._pngChunk('iCCP', [
          ...[...ascii.encode('icc'), 0, 0],
          ...const ZLibEncoder().encode([1, 2, 3]),
        ]),
        ..._pngChunk('tEXt', [...ascii.encode('key'), 0, 65]),
        ..._pngChunk('acTL', [..._be32(4), ..._be32(0)]),
        ..._fctl(0, 2),
        ..._idat(List.filled(6, 0)),
        for (var i = 1; i < 4; ++i) ...[
          ..._fctl(2 * i - 1, 1),
          ..._pngChunk('fdAT', [
            ..._be32(2 * i),
            ...const ZLibEncoder().encode([0, i])
          ]),
        ],
        ..._pngChunk('IEND', []),
      ]);
      final image = decodePng(png)!;
      expect(image.numFrames, equals(4));
      for (final frame in image.frames) {
        expect(frame.textData, equals({'key': 'A'}));
        expect(frame.iccProfile?.decompressed(), equals([1, 2, 3]));
      }
      expect(image.frames[3].iccProfile, same(image.frames[1].iccProfile));
      expect(image.frames[3].textData, same(image.frames[1].textData));
      expect(image.frames[3].getPixel(0, 0).r, equals(3));
      expect(image.frames[1].getPixel(0, 0).r, equals(1));
    });

    test('PNG with many bKGD chunks', () {
      final bkgd = _pngChunk('bKGD', [0]);
      final png = (BytesBuilder()
            ..add(_pngSignature)
            ..add(_ihdr(1, 1, colorType: 3))
            ..add(_pngChunk('PLTE', [1, 2, 3]))
            ..add(_pngChunk('tRNS', List.filled(1 << 19, 1)))
            ..add([for (var i = 0; i < 20000; ++i) ...bkgd])
            ..add(_idat([0, 0]))
            ..add(_pngChunk('IEND', [])))
          .takeBytes();
      final watch = Stopwatch()..start();
      final decoder = PngDecoder();
      expect(decoder.decode(png)?.width, equals(1));
      expect(decoder.info.backgroundColor?.a, equals(255));
      expect(watch.elapsedMilliseconds, lessThan(2000));
    });

    test('ICO entries sharing an image', () {
      final png = encodePng(Image(width: 10, height: 10));
      expect(decodeIco(_ico(3, png))?.numFrames, equals(3));
      expect(() => decodeIco(_ico(1000, png)), _throwsWith('share'));
    });

    test('ICO images that are not complete count as pixels', () {
      final png = [
        ..._pngSignature,
        ..._ihdr(100, 100),
        ..._idat([0])
      ];
      final end = _pngChunk('IEND', []);
      final ico = _ico(3, [...png, ...end], shared: false);
      expect(() => IcoDecoder(maxPixels: 25000).decode(ico),
          _throwsWith('exceed'));
      expect(IcoDecoder(maxPixels: 30000).decode(ico), isNull);
    });

    test('GIF with only clear codes', () {
      final gif = (BytesBuilder()
            ..add(ascii.encode('GIF89a'))
            ..add([1, 0, 1, 0, 0, 0, 0])
            ..add([0x2c, 0, 0, 0, 0, 1, 0, 1, 0, 0])
            ..addByte(0) // the code size, so each 1 bit is a clear code
            ..add([
              for (var i = 0; i < 1000; ++i) ...[
                255,
                ...List.filled(255, 255),
              ],
            ])
            ..add([0, 0x3b]))
          .takeBytes();
      final watch = Stopwatch()..start();
      expect(() => decodeGif(gif), _throwsImage);
      expect(watch.elapsedMilliseconds, lessThan(1000));
    });

    test('EXR chunks sharing data', () {
      // Each line has its own offset, to one chunk of RLE data.
      final header = _exrHeader(1, 200, 1, 1);
      final chunk = header.length + 200 * 8;
      final exr = Uint8List.fromList([
        ...header,
        for (var i = 0; i < 200; ++i) ...[..._le32(chunk), ..._le32(0)],
        ..._le32(0),
        ..._le32(1000),
        for (var i = 0; i < 500; ++i) ...[0, 128],
      ]);
      expect(() => decodeExr(exr), _throwsWith('share'));
    });

    test('EXR tiles larger than the image', () {
      // The buffers for a whole tile would need 128 GB.
      final header = _exrHeader(1, 1, 4, 256, tileSize: 16384);
      final watch = Stopwatch()..start();
      expect(() => decodeExr(Uint8List.fromList([...header, 0, 0, 0, 0])),
          _throwsWith('Truncated'));
      expect(watch.elapsedMilliseconds, lessThan(1000));
    });

    test('EXR long Huffman codes', () {
      // The code of symbol i has i + 1 bits, and the last two have 20.
      const numSymbols = 21;
      int length(int i) => i < 20 ? i + 1 : 20;
      final bits = StringBuffer();
      void put(int value, int count) =>
          bits.write(value.toRadixString(2).padLeft(count, '0'));
      List<int> takeBytes() {
        while (bits.length % 8 != 0) {
          bits.write('0');
        }
        final s = bits.toString();
        bits.clear();
        return [
          for (var i = 0; i < s.length; i += 8)
            int.parse(s.substring(i, i + 8), radix: 2),
        ];
      }

      for (var i = 0; i < numSymbols; ++i) {
        put(length(i), 6);
      }
      put(0, 6); // the run length symbol isn't used
      final table = takeBytes();

      // The same canonical codes as the decoder: longer codes are lower.
      final codes = <int>[];
      final next = List<int>.filled(22, 0);
      var c = 0;
      for (var l = 20; l > 0; --l) {
        final n = [
          for (var i = 0; i < numSymbols; ++i)
            if (length(i) == l) i,
        ].length;
        next[l] = c;
        c = (c + n) >> 1;
      }
      for (var i = 0; i < numSymbols; ++i) {
        codes.add(next[length(i)]++);
      }
      final symbols = [
        for (var i = 0; i < 200; ++i) (i * 7) % numSymbols,
        ...List.filled(20, 0),
      ];
      for (final s in symbols) {
        put(codes[s], length(s));
      }
      final numBits = bits.length;
      final data = takeBytes();
      final bytes = Uint8List.fromList([
        ..._le32(0),
        ..._le32(numSymbols),
        ..._le32(0),
        ..._le32(numBits),
        ..._le32(0),
        ...table,
        ...data,
      ]);
      final out = Uint16List(symbols.length);
      ExrHuffman.uncompress(
          InputBuffer(bytes), bytes.length, out, symbols.length);
      expect(out, equals(symbols));
    });

    test('TIFF fax tiles with a negative byte count', () {
      // All tiles use the same data, up to the end of the file.
      final tiff = _tiff([
        (256, 4, [2000]), // ImageWidth
        (257, 4, [1]), // ImageLength
        (258, 4, [1]), // BitsPerSample
        (259, 4, [2]), // Compression: fax
        (262, 4, [0]), // PhotometricInterpretation
        (322, 4, [1]), // TileWidth
        (323, 4, [1]), // TileLength
        (324, 1, List.filled(2000, 200)), // TileOffsets
        (325, 6, List.filled(2000, 255)), // TileByteCounts: -1
      ], List.filled(50000, 0xdb));
      expect(() => TiffDecoder(maxPixels: 10000).decode(tiff),
          _throwsWith('too much data'));
    });

    test('TIFF pages with overlapping directories', () {
      // Each directory starts 12 bytes after the one before it.
      const pages = 50;
      const entries = 10000;
      final bytes = Uint8List(8 + (pages + entries) * 12 + 6);
      final data = ByteData.sublistView(bytes)
        ..setUint32(0, 0x49492a00)
        ..setUint32(4, 8, Endian.little);
      for (var i = 0; i < pages + entries; ++i) {
        final offset = 8 + i * 12;
        data
          ..setUint16(offset, i < pages ? entries : 0, Endian.little)
          ..setUint16(offset + 2, i.isEven ? 256 : 257, Endian.little)
          ..setUint16(offset + 4, 3, Endian.little)
          ..setUint32(offset + 6, 1, Endian.little)
          ..setUint16(offset + 10, 1, Endian.little);
      }
      for (var i = 0; i < pages; ++i) {
        // The next directory is after the entries of this one.
        data.setUint32(
            8 + i * 12 + 2 + entries * 12, 8 + (i + 1) * 12, Endian.little);
      }
      expect(() => TiffDecoder().startDecode(bytes), _throwsWith('tag data'));
    });

    test('small TIFF tiles sharing a large zlib stream', () {
      final stream = const ZLibEncoder().encode(Uint8List(8000000));
      const offset = 8 + 2 + 9 * 12 + 4 + 2 * 300 * 4;
      final tiff = _tiff([
        (256, 4, [300]), // ImageWidth
        (257, 4, [1]), // ImageLength
        (258, 4, [8]), // BitsPerSample
        (259, 4, [8]), // Compression: Deflate
        (262, 4, [1]), // PhotometricInterpretation
        (322, 4, [1]), // TileWidth
        (323, 4, [1]), // TileLength
        (324, 4, List.filled(300, offset)), // TileOffsets
        (325, 4, List.filled(300, stream.length)), // TileByteCounts
      ], stream);
      final watch = Stopwatch()..start();
      expect(decodeTiff(tiff)?.width, equals(300));
      expect(watch.elapsedMilliseconds, lessThan(1500));
    });

    test('EXIF entries sharing their values', () {
      // All the values are the entries themselves.
      const count = 1000;
      final bytes = Uint8List(8 + 2 + count * 12 + 4);
      final data = ByteData.sublistView(bytes)
        ..setUint32(0, 0x49492a00)
        ..setUint32(4, 8, Endian.little)
        ..setUint16(8, count, Endian.little);
      for (var i = 0; i < count; ++i) {
        data
          ..setUint16(10 + i * 12, 1000 + i, Endian.little)
          ..setUint16(12 + i * 12, 5, Endian.little) // RATIONAL
          ..setUint32(14 + i * 12, 1000, Endian.little)
          ..setUint32(18 + i * 12, 10, Endian.little);
      }
      final exif = ExifData.fromInputBuffer(InputBuffer(bytes));
      var size = 0;
      for (final value in exif.imageIfd.values) {
        size += value.dataSize;
      }
      expect(size, lessThan(3 * bytes.length));
    });

    test('PSD layer without width and a huge height', () {
      final psd = _psdWithLayer(0x7fffffff, 0, [], [0, 1, 0, 0]);
      expect(() => decodePsd(psd), _throwsImage);
    });

    test('PSD layer effects past the end of their section', () {
      const count = 6000;
      final effects = [
        for (var i = 0; i < count; ++i) ...[
          ...ascii.encode('8BIMlrFX'),
          ..._be32(4),
          ..._be16(0),
          ..._be16(count - 1 - i),
        ],
      ];
      final watch = Stopwatch()..start();
      final psd = _psdWithLayer(1, 1, effects, [0, 0, 5]);
      expect(PsdDecoder().startDecode(psd), isNotNull);
      expect(watch.elapsedMilliseconds, lessThan(1000));
    });

    test('font with many unfinished entities', () {
      final text = '&' * 300000;
      final watch = Stopwatch()..start();
      final font = BitmapFont.fromFnt(
          '<?xml?><font><info face="$text&amp;&#65;&#x42;"/></font>',
          Image(width: 1, height: 1));
      expect(font.face, equals('$text&AB'));
      expect(watch.elapsedMilliseconds, lessThan(2000));
    });

    test('font pages that use the same file', () {
      final png = encodePng(Image(width: 100, height: 100));
      Uint8List zip(int pages, {required bool shared}) {
        final fnt = [
          for (var i = 0; i < pages; ++i)
            'page id=$i file="${shared ? 0 : i}.png"',
          [
            'char id=65 x=0 y=0 width=0 height=100',
            'xoffset=0 yoffset=0 xadvance=1 page=0 chnl=15',
          ].join(' '),
        ].join('\n');
        final archive = Archive()..addFile(ArchiveFile.string('a.fnt', fnt));
        for (var i = 0; i < pages; ++i) {
          archive.addFile(ArchiveFile.bytes('$i.png', png));
        }
        return Uint8List.fromList(ZipEncoder().encode(archive));
      }

      final saved = Decoder.defaultMaxPixels;
      addTearDown(() => Decoder.defaultMaxPixels = saved);
      Decoder.defaultMaxPixels = 25000;
      final font = readFontZip(zip(5, shared: true));
      expect(font.characters[65]?.height, equals(100));
      expect(() => readFontZip(zip(5, shared: false)), _throwsWith('exceed'));
    });
  });
}

final _throwsImage = throwsA(isA<ImageException>());
