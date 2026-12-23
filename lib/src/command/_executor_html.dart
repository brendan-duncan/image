import 'dart:typed_data';

import '../image/image.dart';
import 'command.dart';
import 'execute_result.dart';

/// Runs [command] in a new isolate on native platforms and locally on the web
/// and returns the image, bytes and object results together. A null command
/// gives an empty result. Execution errors propagate.
Future<ExecuteResult> executeCommandAsync(Command? command) async {
  await command?.execute();
  return ExecuteResult(
      command?.outputImage, command?.outputBytes, command?.outputObject);
}

/// Runs [command] on the current isolate and returns the final image. Returns
/// null if the command or requested output is absent. Execution errors
/// propagate.
Future<Image?> executeCommandImage(Command? command) async {
  await command?.execute();
  return command?.outputImage;
}

/// Runs [command] in a new isolate on native platforms and locally on the web
/// and returns the final image. Returns null if the command or requested
/// output is absent. Execution errors propagate.
Future<Image?> executeCommandImageAsync(Command? command) async {
  await command?.execute();
  return command?.outputImage;
}

/// Runs [command] on the current isolate and returns the final encoded bytes.
/// Returns null if the command or requested output is absent. Execution errors
/// propagate.
Future<Uint8List?> executeCommandBytes(Command? command) async {
  await command?.execute();
  return command?.outputBytes;
}

/// Runs [command] in a new isolate on native platforms and locally on the web
/// and returns the final encoded bytes. Returns null if the command or
/// requested output is absent. Execution errors propagate.
Future<Uint8List?> executeCommandBytesAsync(Command? command) async {
  await command?.execute();
  return command?.outputBytes;
}
