import 'dart:io';

import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/element/element.dart';

// The package uses its own @internal annotation.
bool _internal(Element element) =>
    element.metadata.annotations.any((a) => a.toSource() == '@internal');

Future<void> main() async {
  final path = File('lib/image.dart').resolveSymbolicLinksSync();
  final unit = await resolveFile(path: path) as ResolvedUnitResult;
  final api = unit.libraryElement.exportNamespace.definedNames2;
  final missing = <String>[];
  var functions = 0;
  var methods = 0;
  var named = 0;

  void check(ExecutableElement e, String label) {
    final doc = e.documentationComment ?? '';
    if (doc.replaceAll(RegExp(r'[/\s*]'), '').isEmpty) {
      missing.add(label);
      return;
    }
    for (final parameter in e.formalParameters.where((p) => p.isNamed)) {
      named++;
      if (!doc.contains('[${parameter.name}]')) {
        missing.add('$label [${parameter.name}]');
      }
    }
  }

  for (final e in api.values.toSet()) {
    if (_internal(e)) continue;
    if (e is TopLevelFunctionElement) {
      functions++;
      check(e, e.displayName);
    } else if (e is InstanceElement) {
      for (final m in e.methods) {
        if (!m.isPublic ||
            !m.isOriginDeclaration ||
            m.isOperator ||
            _internal(m)) {
          continue;
        }
        // Implementations can inherit the documentation of their interface.
        if (!m.isStatic &&
            e is InterfaceElement &&
            e.allSupertypes.any((s) => s.element.getMethod(m.name!) != null)) {
          continue;
        }
        methods++;
        check(m, '${e.displayName}.${m.displayName}');
      }
    }
  }

  stdout.writeln('Checked $functions functions, $methods methods and '
      '$named named parameters.');
  if (missing.isNotEmpty || functions == 0 || methods == 0) {
    stderr.writeln('Missing API documentation:\n${missing.join('\n')}');
    exitCode = 1;
  }

  await _runExamples();
}

// Compile the examples together, with a separate library for each complete
// program. All file operations run in a temporary directory with test images.
Future<void> _runExamples() async {
  final temp = Directory.systemTemp.createTempSync('image_examples_');
  try {
    final imports = StringBuffer();
    final calls = StringBuffer();
    var programs = 0;
    var snippets = 0;
    final fence = RegExp(r'^```dart\n(.*?)^```', multiLine: true, dotAll: true);
    for (final path in ['README.md', 'doc/tutorial.md']) {
      final before = programs;
      final text = File(path).readAsStringSync().replaceAll('\r\n', '\n');
      for (final block in fence.allMatches(text)) {
        final code = block[1]!;
        final main = RegExp(r'\bmain\(([^)]*)\)').firstMatch(code);
        if (main == null) continue;
        final id = 'program$programs';
        File('${temp.path}/$id.dart').writeAsStringSync(code);
        imports.writeln("import '$id.dart' as $id;");
        final args = main[1]!.isEmpty
            ? ''
            : path == 'README.md'
                ? "['test.png']"
                : "['samples']";
        calls.writeln('await $id.main($args);');
        programs++;
      }
      if (programs == before) throw StateError('No runnable programs in $path');
    }
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync().replaceAll('\r\n', '\n');
      if (!source.contains('/// ```dart')) continue;
      final text = source.replaceAll(RegExp(r'^ */// ?', multiLine: true), '');
      for (final block in fence.allMatches(text)) {
        // Each example has its own scope and a fresh image.
        calls.writeln('''
// ${file.path}
{
  final image = sample.clone();
  ${block[1]}
}
''');
        snippets++;
      }
    }
    if (snippets == 0) throw StateError('No API examples found in lib/');
    final runner = File('${temp.path}/run.dart')..writeAsStringSync('''
import 'dart:io';
import 'package:image/image.dart' as img;
$imports

Future<void> main() async {
  final sample = img.Image(width: 64, height: 48);
  img.fill(sample, color: img.ColorRgb8(40, 180, 90));
  final bytes = img.encodeJpg(sample);
  Directory('samples').createSync();
  for (final path in ['photo.jpg', 'test.jpg', 'samples/test.jpg']) {
    File(path).writeAsBytesSync(bytes);
  }
  await img.encodePngFile('test.png', sample);
  final anim = sample.clone();
  img.fill(anim.addFrame(), color: img.ColorRgb8(255, 0, 0));
  await img.encodeGifFile('animated.gif', anim);
  $calls
  final masked = await img.decodePngFile('masked.png');
  final photo = img.decodeJpg(bytes)!;
  if (masked?.getPixel(0, 0).a != photo.getPixel(0, 0).luminance.toInt()) {
    throw StateError('Expected the photo luminance in the alpha channel');
  }
  // Splitting 64 pixels into three columns leaves a pixel for the last one.
  for (var i = 0; i < 6; i++) {
    final tile = await img.decodePngFile('tile_\$i.png');
    if (tile?.width != [21, 21, 22][i % 3] || tile?.height != 24) {
      throw StateError('Unexpected dimensions for tile \$i');
    }
  }
  // Frame zero also holds the animation. Each exported PNG must be still.
  for (var i = 0; i < 2; i++) {
    final frame = await img.decodePngFile('animated_\$i.png');
    if (frame?.numFrames != 1) throw StateError('Expected a still PNG');
  }
}
''');
    final packages = File('.dart_tool/package_config.json').absolute.path;
    final result = await Process.run(
      Platform.resolvedExecutable,
      ['--packages=$packages', runner.path],
      workingDirectory: temp.path,
    );
    if (result.exitCode != 0) {
      stderr
        ..write(result.stdout)
        ..write(result.stderr);
      throw StateError('Documentation examples failed');
    }
    stdout.writeln('Ran $programs programs and $snippets API examples.');
  } finally {
    temp.deleteSync(recursive: true);
  }
}
