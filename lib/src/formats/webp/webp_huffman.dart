import 'dart:typed_data';

import '../../util/_internal.dart';
import 'vp8l.dart';
import 'vp8l_bit_reader.dart';

@internal
class HuffmanCode32 {
  int bits = 0;
  int value = 0;
}

@internal
class HuffmanCodeList {
  // The value and the number of bits of each code, in one integer. An image can
  // have millions of them.
  final Int32List htree;
  int offset;
  HuffmanCodeList(int size)
      : htree = Int32List(size),
        offset = 0;

  HuffmanCodeList.from(HuffmanCodeList other, int offset)
      : htree = other.htree,
        offset = other.offset + offset;

  int get length => htree.length - offset;

  int bits(int index) => htree[offset + index] & 0xff;

  int value(int index) => htree[offset + index] >> 8;

  void set(int index, int bits, int value) {
    htree[offset + index] = (value << 8) | bits;
  }
}

// A group of huffman trees.
@internal
class HTreeGroup {
  final List<HuffmanCodeList> htrees;
  bool isTrivialLiteral = false;
  int literalArb = 0;
  bool isTrivialCode = false;
  bool usePackedTable = false;
  // Most groups don't use it.
  late final packedTable = List<HuffmanCode32>.generate(
      VP8L.huffmanPackedTableSize, (_) => HuffmanCode32(),
      growable: false);

  HTreeGroup()
      : htrees = List<HuffmanCodeList>.generate(
            VP8L.huffmanCodesPerMetaCode, (_) => HuffmanCodeList(0),
            growable: false);

  HuffmanCodeList operator [](int index) => htrees[index];

  int readSymbol(int table, VP8LBitReader br) {
    var val = br.prefetchBits();
    var tableIndex = val & huffmanTableMask;
    final codes = htrees[table];
    final nbits = codes.bits(tableIndex) - huffmanTableBits;
    if (nbits > 0) {
      br.bitPos += huffmanTableBits;
      val = br.prefetchBits();
      tableIndex += codes.value(tableIndex);
      tableIndex += val & ((1 << nbits) - 1);
    }
    br.bitPos += codes.bits(tableIndex);
    return codes.value(tableIndex);
  }

  static const huffmanTableBits = 8;
  static const huffmanTableMask = (1 << huffmanTableBits) - 1;
}

@internal
class HuffmanTablesSegment {
  HuffmanCodeList? start;
  HuffmanCodeList? currentTable;
  HuffmanTablesSegment? next;
  int currentOffset = 0;
  int size = 0;
}

@internal
class HuffmanTables {
  HuffmanTablesSegment root = HuffmanTablesSegment();
  HuffmanTablesSegment? currentSegment;

  HuffmanTables(int size) {
    currentSegment = root;
    final start = HuffmanCodeList(size);
    root
      ..next = null
      ..size = size
      ..start = start
      ..currentTable = start;
  }
}
