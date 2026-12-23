import 'dart:isolate';
import 'dart:typed_data';

import '../image/image.dart';
import 'command.dart';
import 'execute_result.dart';

// Isolate.run sends the result back without copying it, and rethrows an
// error from the command here, so the returned future always completes.

Future<ExecuteResult> _getResult(Command? command) async {
  Object? exception;
  try {
    await command?.execute();
  } catch (e) {
    exception = e;
  }
  return ExecuteResult(
      command?.outputImage, command?.outputBytes, command?.outputObject,
      exception: exception);
}

/// Runs [command] in a new isolate on native platforms and locally on the web
/// and returns the image, bytes and object results together. A null command
/// gives an empty result. Execution errors propagate.
Future<ExecuteResult> executeCommandAsync(Command? command) async {
  final result = await Isolate.run(() => _getResult(command));
  // Don't throw instances of classes that don't extend either 'Exception' or
  // 'Error'.
  if (result.exception is Error) {
    throw result.exception as Error;
  } else if (result.exception is Exception) {
    throw result.exception as Exception;
  } else if (result.exception != null) {
    // Rethrow any other thrown object as-is so the failure isn't silent.
    Error.throwWithStackTrace(result.exception!, StackTrace.current);
  }
  return result;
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
Future<Image?> executeCommandImageAsync(Command? command) =>
    Isolate.run(() async {
      await command?.execute();
      return command?.outputImage;
    });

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
Future<Uint8List?> executeCommandBytesAsync(Command? command) =>
    Isolate.run(() async {
      await command?.execute();
      return command?.outputBytes;
    });
