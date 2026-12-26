import 'dart:typed_data';

import '../../util/input_buffer.dart';

class LzwDecoder {
  LzwDecoder() {
    for (var i = 0; i < 256; i++) {
      _table[i] = i;
    }
  }

  void decode(InputBuffer p, List<int> out) {
    _out = out;
    final outLen = out.length;
    _outPointer = 0;
    _data = p.buffer as Uint8List;
    _dataLength = p.end;
    _bytePointer = p.offset;

    // LZW written before libtiff 5 packs codes LSB first and widens them a
    // code later; it starts with a clear code, which reads as 00 01 that way.
    _compat = p.length >= 2 &&
        _data[_bytePointer] == 0 &&
        (_data[_bytePointer + 1] & 0x01) != 0;

    _initializeStringTable();

    //_bitPointer = 0;
    _nextData = 0;
    _nextBits = 0;

    var oldCode = 0;
    //int num = 0;

    var code = _getNextCode();
    while ((code != 257) && _outPointer < outLen) {
      if (code == 256) {
        _initializeStringTable();
        //num++;
        code = _getNextCode();
        _bufferLength = 0;
        if (code == 257) {
          break;
        }

        _out[_outPointer++] = code;
        oldCode = code;
      } else {
        if (code < _tableIndex!) {
          _getString(code);
          for (var i = _bufferLength - 1; i >= 0; --i) {
            _out[_outPointer++] = _buffer[i];
          }
          _addString(oldCode, _buffer[_bufferLength - 1]);
          oldCode = code;
        } else {
          _getString(oldCode);
          for (var i = _bufferLength - 1; i >= 0; --i) {
            _out[_outPointer++] = _buffer[i];
          }
          _out[_outPointer++] = _buffer[_bufferLength - 1];
          _addString(oldCode, _buffer[_bufferLength - 1]);

          oldCode = code;
        }
      }

      //num++;
      code = _getNextCode();
    }
  }

  void _addString(int string, int newString) {
    if (_tableIndex! > _lzMaxCode) {
      return;
    }
    _table[_tableIndex!] = newString;
    _prefix[_tableIndex!] = string;
    _tableIndex = _tableIndex! + 1;

    // Compat codes widen once the table is full, others one entry early.
    final next = _compat ? _tableIndex! : _tableIndex! + 1;
    if (next == 512) {
      _bitsToGet = 10;
    } else if (next == 1024) {
      _bitsToGet = 11;
    } else if (next == 2048) {
      _bitsToGet = 12;
    }
  }

  void _getString(int code) {
    _bufferLength = 0;
    var c = code;
    _buffer[_bufferLength++] = _table[c];
    c = _prefix[c];
    while (c != _noSuchCode) {
      _buffer[_bufferLength++] = _table[c];
      c = _prefix[c];
    }
  }

  // Returns the next 9, 10, 11 or 12 bits
  int _getNextCode() {
    if (_bytePointer >= _dataLength) {
      return 257;
    }

    if (_compat) {
      while (_nextBits < _bitsToGet) {
        if (_bytePointer >= _dataLength) {
          return 257;
        }
        _nextData |= _data[_bytePointer++] << _nextBits;
        _nextBits += 8;
      }
      final code = _nextData & _andTable[_bitsToGet - 9];
      _nextData >>= _bitsToGet;
      _nextBits -= _bitsToGet;
      return code;
    }

    while (_nextBits < _bitsToGet) {
      if (_bytePointer >= _dataLength) {
        return 257;
      }
      _nextData = ((_nextData << 8) + _data[_bytePointer++]) & 0xffffffff;
      _nextBits += 8;
    }

    _nextBits -= _bitsToGet;
    final code = (_nextData >> _nextBits) & _andTable[_bitsToGet - 9];

    return code;
  }

  // Initialize the string table. Data can clear it before every code, so only
  // the strings that were added are removed.
  void _initializeStringTable() {
    _table.fillRange(258, _tableIndex!, 0);
    _prefix.fillRange(258, _tableIndex!, _noSuchCode);

    _bitsToGet = 9;

    _tableIndex = 258;
  }

  int _bitsToGet = 9;
  bool _compat = false;
  int _bytePointer = 0;
  //int _bitPointer = 0;
  int _nextData = 0;
  int _nextBits = 0;
  late Uint8List _data;
  late int _dataLength;

  late List<int> _out;
  late int _outPointer;

  final _buffer = Uint8List(4096);
  final _table = Uint8List(_lzMaxCode + 1);
  final _prefix = Uint32List(_lzMaxCode + 1)
    ..fillRange(0, _lzMaxCode + 1, _noSuchCode);
  int? _tableIndex = 258;
  late int _bufferLength;

  static const _lzMaxCode = 4095;
  static const _noSuchCode = 4098;
  static const _andTable = [511, 1023, 2047, 4095];
}
