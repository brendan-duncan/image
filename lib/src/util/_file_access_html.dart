import 'dart:typed_data';

/// Whether this platform supports reading and writing local files. Returns
/// false in a browser.
bool supportsFileAccess() => false;

/// Reads all bytes at [path]. Returns null on the web. Missing files and other
/// file system errors propagate on native platforms.
Future<Uint8List?> readFile(String path) async => null;

/// Writes [bytes] to [path], creating parent directories and replacing
/// existing contents. Returns true if the file exists after writing, or false
/// on the web. File errors propagate.
Future<bool> writeFile(String path, Uint8List bytes) async => false;
