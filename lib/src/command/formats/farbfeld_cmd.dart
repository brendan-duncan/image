import 'dart:typed_data';

import '../../formats/formats.dart';
import '../command.dart';

// Decode a farbfeld Image from byte [data].
class DecodeFarbfeldCmd extends Command {
  Uint8List data;

  DecodeFarbfeldCmd(Command? input, this.data) : super(input);

  @override
  Future<void> executeCommand() async {
    await input?.execute();
    outputImage = decodeFarbfeld(data);
  }
}

// Decode a farbfeld from a file at the given [path].
class DecodeFarbfeldFileCmd extends Command {
  String path;

  DecodeFarbfeldFileCmd(Command? input, this.path) : super(input);

  @override
  Future<void> executeCommand() async {
    await input?.execute();
    outputImage = await decodeFarbfeldFile(path);
  }
}

// Encode an Image to the farbfeld format.
class EncodeFarbfeldCmd extends Command {
  EncodeFarbfeldCmd(Command? input) : super(input);

  @override
  Future<void> executeCommand() async {
    await input?.execute();
    outputImage = input?.outputImage;
    if (outputImage != null) {
      outputBytes = encodeFarbfeld(outputImage!);
    }
  }
}

// Encode an Image to the farbfeld format and write it to a file at the given
// [path].
class EncodeFarbfeldFileCmd extends EncodeFarbfeldCmd {
  String path;

  EncodeFarbfeldFileCmd(Command? input, this.path) : super(input);

  @override
  Future<void> executeCommand() async {
    await input?.execute();
    outputImage = input?.outputImage;
    if (outputImage != null) {
      await encodeFarbfeldFile(path, outputImage!);
    }
  }
}
