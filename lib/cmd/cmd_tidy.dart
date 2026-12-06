import 'dart:io';

import 'package:path/path.dart' as p;

Future<void> cmdTidy(List<String> args) async {
  if (args.isNotEmpty) {
    stderr.writeln('Usage: castles tidy');
    exitCode = 1;
    return;
  }

  final commandFile = File.fromUri(Platform.script).absolute;
  final castlesRoot = commandFile.parent.parent.path;

  final script = p.join(
    castlesRoot,
    'lib',
    'tool',
    'flutter_tidy.dart',
  );

  print('Command file: ${commandFile.path}');
  print('Castles root: $castlesRoot');
  print('Script: $script');

  if (!File(script).existsSync()) {
    stderr.writeln('Flutter Tidy script not found.');
    exitCode = 1;
    return;
  }

  final result = await Process.run(
    Platform.resolvedExecutable,
    ['run', script],
    workingDirectory: Directory.current.path,
    runInShell: true,
  );

  stdout.write(result.stdout);
  stderr.write(result.stderr);

  exitCode = result.exitCode;
}