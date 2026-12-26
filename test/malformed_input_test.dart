// Malformed and malicious inputs must fail quickly and cleanly: no hangs, no
// huge allocations, and no errors other than ImageException.
//
// The inputs are built in memory, so this also runs on the web.

import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart';
import 'package:test/test.dart';

final _throwsImageException = throwsA(isA<ImageException>());

// An animation of [numFrames] frames of [width] x [height].
Image _animation(int width, int height, int numFrames) {
  final image = Image(width: width, height: height);
  for (var i = 1; i < numFrames; ++i) {
    image.addFrame(
        Image(width: width, height: height)..clear(ColorRgb8(i * 40, 0, 0)));
  }
  return image;
}

// A JPEG holding an APP1 EXIF segment with the given TIFF structure.
Uint8List _jpegWithExif(List<int> tiff) {
  final app1 = [...'Exif'.codeUnits, 0, 0, ...tiff];
  final length = app1.length + 2;
  return Uint8List.fromList([
    0xff, 0xd8, //
    0xff, 0xe1, length >> 8, length & 0xff, ...app1,
    0xff, 0xd9,
  ]);
}

/// A TIFF whose pages are a row or column of [numTiles] tiles that share
/// [dataLength] bytes of data.
Uint8List _tiledTiff(int pages, int numTiles, int tileWidth, int tileHeight,
    {int compression = 1, int dataLength = 1, int byteCount = -1}) {
  if (byteCount < 0) {
    byteCount = dataLength;
  }
  final wide = tileWidth > tileHeight;
  final size = 8 + pages * (114 + numTiles * 8);
  final bytes = Uint8List(size + dataLength)
    ..fillRange(size, size + dataLength, 0x80); // PackBits without output
  final data = ByteData.sublistView(bytes)
    ..setUint32(0, 0x49492a00)
    ..setUint32(4, 8, Endian.little);
  var offset = 8;
  for (var i = 0; i < pages; ++i) {
    final lists = offset + 114;
    final next = lists + numTiles * 8;
    data.setUint16(offset, 9, Endian.little);
    offset += 2;
    for (final (tag, count, value) in [
      (256, 1, wide ? 1 : numTiles), // ImageWidth
      (257, 1, wide ? numTiles : 1), // ImageLength
      (258, 1, 8), // BitsPerSample
      (259, 1, compression),
      (262, 1, 1), // PhotometricInterpretation
      (322, 1, tileWidth),
      (323, 1, tileHeight),
      (324, numTiles, numTiles == 1 ? size : lists), // TileOffsets
      // TileByteCounts
      (325, numTiles, numTiles == 1 ? byteCount : lists + numTiles * 4),
    ]) {
      data
        ..setUint16(offset, tag, Endian.little)
        ..setUint16(offset + 2, 4, Endian.little) // LONG
        ..setUint32(offset + 4, count, Endian.little)
        ..setUint32(offset + 8, value, Endian.little);
      offset += 12;
    }
    data.setUint32(offset, i + 1 < pages ? next : 0, Endian.little);
    for (var t = 0; t < numTiles; ++t) {
      data
        ..setUint32(lists + t * 4, size, Endian.little)
        ..setUint32(lists + (numTiles + t) * 4, byteCount, Endian.little);
    }
    offset = next;
  }
  return bytes;
}

void main() {
  group('malformed input', () {
    test('EXIF IFDs that form a cycle', () {
      // Two empty IFDs that point at each other.
      final jpeg = _jpegWithExif([
        0x49, 0x49, 0x2a, 0x00, 8, 0, 0, 0, // little endian, first IFD at 8
        0, 0, 14, 0, 0, 0, // 0 entries, next IFD at 14
        0, 0, 8, 0, 0, 0, // 0 entries, next IFD at 8
      ]);
      final exif = decodeJpgExif(jpeg);
      expect(exif, isNotNull);
      expect(exif!.directories.length, lessThanOrEqualTo(2));
    });

    test('TIFF IFDs that form a cycle', () {
      final tiff = encodeTiff(Image(width: 2, height: 2));
      final data = ByteData.sublistView(tiff);
      final bigEndian = tiff[0] == 0x4d;
      final endian = bigEndian ? Endian.big : Endian.little;
      // Point the first IFD's next-IFD offset back at itself.
      final ifd = data.getUint32(4, endian);
      final entries = data.getUint16(ifd, endian);
      data.setUint32(ifd + 2 + entries * 12, ifd, endian);

      expect(TiffDecoder().isValidFile(tiff), isTrue);
      final image = decodeTiff(tiff);
      expect(image, isNotNull);
      expect(image!.numFrames, equals(1));
      expect(decodeImage(tiff)?.numFrames, equals(1));
    });
  });

  test('isValidFile with truncated data', () {
    final small = Image(width: 8, height: 8);
    final files = [
      encodePng(small),
      encodeJpg(small),
      encodeGif(small),
      encodeWebP(small),
      encodeTiff(small),
      encodeBmp(small),
      encodeTga(small),
      encodeIco(small),
      encodePvr(small),
      Uint8List.fromList([0x76, 0x2f, 0x31, 0x01, 2]),
      Uint8List.fromList('8BPS'.codeUnits),
    ];
    final decoders = <Decoder Function()>[
      JpegDecoder.new,
      PngDecoder.new,
      GifDecoder.new,
      WebPDecoder.new,
      TiffDecoder.new,
      PsdDecoder.new,
      ExrDecoder.new,
      BmpDecoder.new,
      FarbfeldDecoder.new,
      PnmDecoder.new,
      TgaDecoder.new,
      IcoDecoder.new,
      PvrDecoder.new,
    ];
    for (final file in files) {
      for (var n = 0; n < file.length && n < 64; ++n) {
        final bytes = Uint8List.sublistView(file, 0, n);
        for (final decoder in decoders) {
          expect(() => decoder().isValidFile(bytes), returnsNormally);
        }
        expect(() => findDecoderForData(bytes), returnsNormally);
      }
    }
  });

  test('truncated files throw only ImageException', () {
    final small = Image(width: 8, height: 8, numChannels: 4);
    final anim = Image(width: 8, height: 8)
      ..addFrame(Image(width: 8, height: 8));
    final files = {
      'png': encodePng(anim),
      'jpg': encodeJpg(small),
      'gif': encodeGif(anim),
      'webp': encodeWebP(anim),
      'tiff': encodeTiff(small),
      'bmp': encodeBmp(small),
      'tga': encodeTga(small),
      'ico': encodeIco(anim),
      'pvr': encodePvr(small),
      'farbfeld': encodeFarbfeld(small),
    };
    for (final e in files.entries) {
      final file = e.value;
      for (var n = 0; n < file.length; n += 1 + n ~/ 16) {
        final bytes = Uint8List.sublistView(file, 0, n);
        try {
          decodeImage(bytes);
          decodeJpgExif(bytes);
        } catch (err) {
          expect(err, isA<ImageException>(), reason: '${e.key} $n bytes');
        }
      }
    }
  });

  test('TIFF data past the end of a view', () {
    // The strip is Deflate data, without the bytes that it announces. They are
    // in the buffer, after the end of the file.
    const data = [0x78, 0x01, 0, 100, 0, 0x9b, 0xff]; // a block of 100 bytes
    final tags = [
      (256, 10), // ImageWidth
      (257, 1), // ImageLength
      (258, 8), // BitsPerSample
      (259, 8), // Compression
      (262, 1), // PhotometricInterpretation
      (273, 98), // StripOffsets
      (279, data.length + 100), // StripByteCounts
    ];
    final buffer = Uint8List(98 + data.length + 100)..setAll(98, data);
    final out = ByteData.sublistView(buffer)
      ..setUint32(0, 0x49492a00)
      ..setUint32(4, 8, Endian.little)
      ..setUint16(8, tags.length, Endian.little);
    for (final (i, (tag, value)) in tags.indexed) {
      out
        ..setUint16(10 + i * 12, tag, Endian.little)
        ..setUint16(12 + i * 12, 4, Endian.little) // LONG
        ..setUint32(14 + i * 12, 1, Endian.little)
        ..setUint32(18 + i * 12, value, Endian.little);
    }
    expect(decodeTiff(buffer), isNotNull);
    final file = Uint8List.sublistView(buffer, 0, 98 + data.length);
    expect(() => decodeTiff(file), _throwsImageException);
    expect(() => decodeTiff(Uint8List.fromList(file)), _throwsImageException);
  });

  test('PVR files are detected', () {
    final pvr = encodePvr(Image(width: 8, height: 8));
    expect(PvrDecoder().isValidFile(pvr), isTrue);
    expect(decodeImage(pvr)?.width, equals(8));
  });

  test('encoding an empty image', () {
    final encoders = <Uint8List Function(Image)>[
      encodePng,
      encodeJpg,
      encodeGif,
      encodeBmp,
      encodeTga,
      encodeTiff,
      encodeIco,
      encodeCur,
      encodePvr,
      encodeWebP,
    ];
    for (final image in [Image.empty(), Image(width: 0, height: 10)]) {
      for (final encode in encoders) {
        expect(() => encode(image), _throwsImageException);
      }
    }
    expect(() => Image(width: -1, height: 10), throwsArgumentError);
  });

  test('TIFF tag with a huge count', () {
    final tiff = encodeTiff(Image(width: 2, height: 2));
    final endian = tiff[0] == 0x4d ? Endian.big : Endian.little;
    final data = ByteData.sublistView(tiff);
    final ifd = data.getUint32(4, endian);
    for (var i = 0; i < data.getUint16(ifd, endian); ++i) {
      final entry = ifd + 2 + i * 12;
      if (data.getUint16(entry, endian) == 273) {
        data.setUint32(entry + 4, 0x7fffffff, endian); // StripOffsets count
      }
    }
    expect(decodeTiff(tiff), isNull);
  });

  test('commands run in an isolate complete when they throw', () async {
    Command failing() => Command()
      ..createImage(width: 1, height: 1)
      ..filter((_) => throw ImageException('failed'));
    const timeout = Duration(seconds: 30);
    await expectLater(executeCommandImageAsync(failing()).timeout(timeout),
        _throwsImageException);
    await expectLater(executeCommandBytesAsync(failing()).timeout(timeout),
        _throwsImageException);
    await expectLater(
        failing().executeThread().timeout(timeout), _throwsImageException);
  });

  test('JPEG with too many scans', () {
    final jpeg = encodeJpg(Image(width: 8, height: 8));
    var sos = 2;
    while (jpeg[sos] != 0xff || jpeg[sos + 1] != 0xda) {
      sos++;
    }
    // Repeat the scan, up to the EOI marker at the end.
    final scan = jpeg.sublist(sos, jpeg.length - 2);
    Uint8List withScans(int count) => Uint8List.fromList([
          ...jpeg.sublist(0, sos),
          for (var i = 0; i < count; ++i) ...scan,
          0xff, 0xd9, //
        ]);
    expect(() => decodeJpg(withScans(101)), _throwsImageException);
    expect(decodeJpg(withScans(100))?.width, 8);
  });

  group('decompression limits', () {
    test('ICC profile', () {
      final deflated = const ZLibEncoder().encodeBytes(Uint8List(64 << 20));
      final icc = IccProfile('icc', IccProfileCompression.deflate, deflated);
      expect(icc.decompressed().length, equals(16 << 20));
    });

    test('TIFF deflate', () {
      // A 2x2 TIFF whose strip is replaced with 64 MB of deflated zeros.
      final tiff = encodeTiff(Image(width: 2, height: 2));
      final endian = tiff[0] == 0x4d ? Endian.big : Endian.little;
      final bomb = const ZLibEncoder().encodeBytes(Uint8List(64 << 20));
      final bytes = Uint8List.fromList([...tiff, ...bomb]);
      final data = ByteData.sublistView(bytes);
      final ifd = data.getUint32(4, endian);
      var patched = 0;
      for (var i = 0; i < data.getUint16(ifd, endian); ++i) {
        final entry = ifd + 2 + i * 12;
        final tag = data.getUint16(entry, endian);
        patched += tag == 259 || tag == 273 || tag == 279 ? 1 : 0;
        if (tag == 259) {
          data.setUint16(entry + 8, 8, endian); // deflate
        } else if (tag == 273) {
          data.setUint32(entry + 8, tiff.length, endian);
        } else if (tag == 279) {
          data.setUint32(entry + 8, bomb.length, endian);
        }
      }
      expect(patched, equals(3));
      final image = decodeTiff(bytes);
      expect(image?.width, equals(2));
    });

    test('font zip', () {
      final fnt = Uint8List(32 << 20)..fillRange(0, 32 << 20, 0x20);
      final zip = ZipEncoder()
          .encode(Archive()..addFile(ArchiveFile('f.fnt', fnt.length, fnt)));
      expect(() => readFontZip(zip), _throwsImageException);
    });

    test('font glyphs larger than the page', () {
      const fnt = 'common lineHeight=1 base=1 pages=1\n'
          'char id=65 x=0 y=0 width=100000 height=100000 xoffset=0 '
          'yoffset=0 xadvance=1 page=0 chnl=0\n';
      final font = readFont(fnt, Image(width: 4, height: 4, numChannels: 4));
      expect(font.characters[65]!.image.width, equals(4));
    });

    test('font glyphs much larger than the pages together', () {
      final fnt = StringBuffer('common lineHeight=1 base=1 pages=1\n');
      for (var i = 0; i < 100; ++i) {
        fnt.write('char id=$i x=0 y=0 width=4 height=4 xoffset=0 '
            'yoffset=0 xadvance=1 page=0 chnl=0\n');
      }
      final page = Image(width: 4, height: 4, numChannels: 4);
      expect(() => readFont(fnt.toString(), page), _throwsImageException);
    });
  });

  group('maxPixels', () {
    final small = Image(width: 64, height: 64);

    test('every decoder', () {
      final files = {
        'png': (encodePng(small), PngDecoder(maxPixels: 1000)),
        'gif': (encodeGif(small), GifDecoder()..maxPixels = 1000),
        'webp': (encodeWebP(small), WebPDecoder()..maxPixels = 1000),
        'tiff': (encodeTiff(small), TiffDecoder(maxPixels: 1000)),
        'bmp': (encodeBmp(small), BmpDecoder(maxPixels: 1000)),
        'tga': (encodeTga(small), TgaDecoder(maxPixels: 1000)),
        'ico': (encodeIco(small), IcoDecoder(maxPixels: 1000)),
        'pvr': (encodePvr(small), PvrDecoder(maxPixels: 1000)),
        'jpg': (encodeJpg(small), JpegDecoder(maxPixels: 1000)),
        'farbfeld': (encodeFarbfeld(small), FarbfeldDecoder(maxPixels: 1000)),
      };
      for (final e in files.entries) {
        final (bytes, decoder) = e.value;
        expect(() => decoder.decode(bytes), _throwsImageException,
            reason: e.key);
      }
    });

    test('TIFF tiles larger than the image', () {
      final decoder = TiffDecoder(maxPixels: 1000);
      final throwsForTiles = throwsA(isA<ImageException>()
          .having((e) => e.message, 'message', contains('TIFF tiles')));
      for (final (width, height) in [(1000, 1), (1, 1000)]) {
        Uint8List tiff(int pages, int numTiles) =>
            _tiledTiff(pages, numTiles, width, height);
        expect(decoder.decode(tiff(1, 4)), isNotNull);
        expect(() => decoder.decode(tiff(1, 5)), throwsForTiles);
        expect(() => decoder.decode(tiff(1, 5), frame: 0), throwsForTiles);
        // The tiles of all the pages count.
        expect(decoder.decode(tiff(4, 1))?.numFrames, equals(4));
        expect(() => decoder.decode(tiff(5, 1)), throwsForTiles);
      }
      for (final maxPixels in [0, 1 << 32]) {
        expect(
            TiffDecoder(maxPixels: maxPixels).decode(_tiledTiff(3, 3, 1000, 1)),
            isNotNull);
      }
    });

    test('TIFF without samples', () {
      for (final compression in [1, 5, 8]) {
        final bytes = Uint8List(8 + 2 + 9 * 12 + 4 + 16);
        final data = ByteData.sublistView(bytes)
          ..setUint32(0, 0x49492a00)
          ..setUint32(4, 8, Endian.little)
          ..setUint16(8, 9, Endian.little);
        for (final (i, (tag, value)) in [
          (256, 4), // ImageWidth
          (257, 4), // ImageLength
          (258, 8), // BitsPerSample
          (259, compression),
          (262, 1), // PhotometricInterpretation
          (273, 122), // StripOffsets
          (277, 0), // SamplesPerPixel
          (279, 16), // StripByteCounts
          (317, 2), // Predictor
        ].indexed) {
          data
            ..setUint16(10 + i * 12, tag, Endian.little)
            ..setUint16(12 + i * 12, 4, Endian.little) // LONG
            ..setUint32(14 + i * 12, 1, Endian.little)
            ..setUint32(18 + i * 12, value, Endian.little);
        }
        expect(() => decodeTiff(bytes), _throwsImageException);
      }
    });

    test('TIFF tiles sharing data', () {
      final decoder = TiffDecoder(maxPixels: 1000);
      final throwsForData = throwsA(isA<ImageException>()
          .having((e) => e.message, 'message', contains('too much data')));
      Uint8List tiff(int pages, int numTiles) =>
          _tiledTiff(pages, numTiles, 1, 1,
              compression: 32773, dataLength: 1000);
      expect(decoder.decode(tiff(1, 2)), isNotNull);
      expect(() => decoder.decode(tiff(1, 4)), throwsForData);
      expect(decoder.decode(tiff(2, 1))?.numFrames, equals(2));
      expect(() => decoder.decode(tiff(4, 1)), throwsForData);
    });

    test('TIFF pages sharing tag values', () {
      // Each page has its own tags, but they all use the same list of values.
      const pages = 100;
      const numValues = 60000;
      const lists = 8 + pages * 78;
      final bytes = Uint8List(lists + numValues)
        ..fillRange(lists, lists + numValues, 1);
      final data = ByteData.sublistView(bytes)
        ..setUint32(0, 0x49492a00)
        ..setUint32(4, 8, Endian.little);
      for (var i = 0; i < pages; ++i) {
        var offset = 8 + i * 78;
        data.setUint16(offset, 6, Endian.little);
        offset += 2;
        for (final (tag, type, count, value) in [
          (256, 4, 1, 1), // ImageWidth
          (257, 4, 1, 1), // ImageLength
          (322, 4, 1, 1), // TileWidth
          (323, 4, 1, 1), // TileLength
          (324, 1, numValues, lists), // TileOffsets
          (325, 1, numValues, lists), // TileByteCounts
        ]) {
          data
            ..setUint16(offset, tag, Endian.little)
            ..setUint16(offset + 2, type, Endian.little)
            ..setUint32(offset + 4, count, Endian.little)
            ..setUint32(offset + 8, value, Endian.little);
          offset += 12;
        }
        data.setUint32(offset, i + 1 < pages ? offset + 4 : 0, Endian.little);
      }
      expect(
          () => TiffDecoder().startDecode(bytes),
          throwsA(isA<ImageException>()
              .having((e) => e.message, 'message', contains('tag data'))));
    });

    test('TIFF fax line with many empty runs', () {
      // Both lines have only empty runs after the first ones, so no changing
      // element of the first line is past the position in the second one.
      const length = 400000;
      const width = 400000;
      const start = 8 + 2 + 9 * 12 + 4;
      final bytes = Uint8List(start + length);
      var bit = 0;
      void put(String code) {
        for (var i = 0; i < code.length && bit < length * 8; ++i, ++bit) {
          if (code[i] == '1') {
            bytes[start + (bit >> 3)] |= 0x80 >> (bit & 7);
          }
        }
      }

      put('001' '000111' '010'); // Horizontal: white 1, black 1
      for (var i = 0; i < 70000; ++i) {
        put('001' '00110101' '0000110111'); // white 0, black 0
      }
      put('0001'); // Pass, to the end of the line
      put('1'); // Vertical: black from 1
      put('001' '010' '00110101'); // black 1, white 0: black from 2
      while (bit < length * 8) {
        put('001' '0000110111' '00110101'); // black 0, white 0
      }
      final data = ByteData.sublistView(bytes)
        ..setUint32(0, 0x49492a00)
        ..setUint32(4, 8, Endian.little)
        ..setUint16(8, 9, Endian.little);
      for (final (i, (tag, value)) in [
        (256, width), // ImageWidth
        (257, 2), // ImageLength
        (258, 1), // BitsPerSample
        (259, 4), // Compression: Group 4 fax
        (262, 1), // PhotometricInterpretation
        (322, width), // TileWidth
        (323, 2), // TileLength
        (324, start), // TileOffsets
        (325, length), // TileByteCounts
      ].indexed) {
        data
          ..setUint16(10 + i * 12, tag, Endian.little)
          ..setUint16(12 + i * 12, 4, Endian.little) // LONG
          ..setUint32(14 + i * 12, 1, Endian.little)
          ..setUint32(18 + i * 12, value, Endian.little);
      }
      final watch = Stopwatch()..start();
      expect(decodeTiff(bytes)?.width, equals(width));
      expect(watch.elapsedMilliseconds, lessThan(3000));

      // A tile that isn't in the file is left empty.
      data.setUint32(18 + 7 * 12, bytes.length + 10, Endian.little);
      expect(decodeTiff(bytes)?.width, equals(width));
    });

    test('Decoder.defaultMaxPixels', () {
      final saved = Decoder.defaultMaxPixels;
      addTearDown(() => Decoder.defaultMaxPixels = saved);
      Decoder.defaultMaxPixels = 64 * 64;
      expect(decodeImage(encodePng(small))?.width, equals(64));
      expect(() => decodeImage(encodePng(Image(width: 65, height: 64))),
          _throwsImageException);
    });

    test('PNG declaring a huge size', () {
      final png = encodePng(Image(width: 1, height: 1));
      // IHDR data starts at 16: width, height, then the CRC at 29.
      ByteData.sublistView(png)
        ..setUint32(16, 100000)
        ..setUint32(20, 100000)
        ..setUint32(29, getCrc32(png.sublist(12, 29)));
      expect(() => decodePng(png), _throwsImageException);
    });

    test('GIF declaring a huge canvas', () {
      final gif = encodeGif(Image(width: 1, height: 1))
        ..fillRange(6, 10, 0xff); // screen width and height
      expect(() => decodeGif(gif), _throwsImageException);
    });

    test('animation frames together', () {
      // 3 frames of 100 pixels each.
      final anim = _animation(10, 10, 3);
      final files = {
        'gif': (encodeGif(anim), GifDecoder()..maxPixels = 250),
        'png': (encodePng(anim), PngDecoder(maxPixels: 250)),
        'webp': (encodeWebP(anim), WebPDecoder()..maxPixels = 250),
        'ico': (encodeIco(anim), IcoDecoder(maxPixels: 250)),
      };
      for (final e in files.entries) {
        final (bytes, decoder) = e.value;
        expect(() => decoder.decode(bytes), _throwsImageException,
            reason: e.key);
        // A single frame is within the limit.
        expect(decoder.decode(bytes, frame: 0), isNotNull, reason: e.key);
      }
    });

    test('PSD declaring a huge size', () {
      final psd = Uint8List(26 + 12 + 2);
      ByteData.sublistView(psd)
        ..setUint32(0, 0x38425053) // 8BPS
        ..setUint16(4, 1) // version
        ..setUint16(12, 3) // channels
        ..setUint32(14, 30000) // height
        ..setUint32(18, 30000) // width
        ..setUint16(22, 8) // depth
        ..setUint16(24, 3); // RGB
      expect(() => decodePsd(psd), _throwsImageException);
    });

    test('PSD with large planes and no data', () {
      final psd = Uint8List(26 + 4 + 4 + 12 + 2);
      ByteData.sublistView(psd)
        ..setUint32(0, 0x38425053) // 8BPS
        ..setUint16(4, 1) // version
        ..setUint16(12, 4) // channels
        ..setUint32(14, 8000) // height
        ..setUint32(18, 8000) // width
        ..setUint16(22, 8) // depth
        ..setUint16(24, 3) // RGB
        ..setUint32(34, 8); // empty layer and mask sections
      expect(() => decodePsd(psd), _throwsImageException);
    });

    test('EXR declaring a huge size', () {
      List<int> int32(int v) =>
          [v & 0xff, v >> 8 & 0xff, v >> 16 & 0xff, v >> 24 & 0xff];
      List<int> attr(String name, String type, List<int> value) => [
            ...name.codeUnits, 0, ...type.codeUnits, 0, //
            ...int32(value.length), ...value,
          ];
      final exr = Uint8List.fromList([
        ...int32(20000630), 2, 0, 0, 0, // magic, version, flags
        ...attr('channels', 'chlist', [
          ...'R'.codeUnits,
          0,
          ...int32(1),
          0,
          0,
          0,
          0,
          ...int32(1),
          ...int32(1),
          0
        ]),
        ...attr('compression', 'compression', [0]),
        ...attr('dataWindow', 'box2i',
            [...int32(0), ...int32(0), ...int32(99999), ...int32(99999)]),
        0,
      ]);
      expect(() => decodeExr(exr), _throwsImageException);
    });

    test('BMP with a negative width', () {
      final bmp = encodeBmp(Image(width: 2, height: 2));
      ByteData.sublistView(bmp).setInt32(18, -2147483648, Endian.little);
      expect(decodeBmp(bmp), isNull);
    });

    test('BMP with too little data for its size', () {
      final bmp = encodeBmp(Image(width: 2, height: 2));
      ByteData.sublistView(bmp).setInt32(22, 10000, Endian.little);
      expect(() => decodeBmp(bmp), _throwsImageException);
    });

    test('PNM with a negative size', () {
      final pnm = Uint8List.fromList('P1\n-2 -2\n0 1 0 1\n'.codeUnits);
      expect(decodePnm(pnm), isNull);
    });

    test('PNM with too little data for its size', () {
      final pnm = Uint8List.fromList('P1\n10000 10000\n0 1 0 1\n'.codeUnits);
      expect(() => decodePnm(pnm), _throwsImageException);
    });
  });
}
