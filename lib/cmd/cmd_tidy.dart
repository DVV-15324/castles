import 'dart:io';

import 'package:path/path.dart' as p;

Future<void> cmdTidy(List<String> args) async {
  if (args.isNotEmpty) {
    stderr.writeln('Usage: castles tidy');
    exitCode = 1;
    return;
  }

  final exeDir = File(Platform.resolvedExecutable).parent.path;

  final castlesRoot = p.normalize(
    p.join(exeDir, '..', '..', '..', '..', '..'),
  );

  final script = p.join(
    castlesRoot,
    'lib',
    'tool',
    'flutter_tidy.dart',
  );

  print('Executable: ${Platform.resolvedExecutable}');
  print('Castles root: $castlesRoot');
  print('Script: $script');

  if (!File(script).existsSync()) {
    stderr.writeln('Flutter Tidy script not found.');
    exitCode = 1;
    return;
  }

  final dartCheck = await Process.run(
    'dart',
    ['--version'],
    runInShell: true,
  );

  if (dartCheck.exitCode != 0) {
    stderr.writeln('Dart SDK not found.');
    stderr.write(dartCheck.stderr);
    exitCode = 1;
    return;
  }

  print('\nRunning Flutter Tidy...\n');

  final result = await Process.run(
    'dart',
    ['run', script],
    workingDirectory: Directory.current.path,
    runInShell: true,
  );

  stdout.write(result.stdout);
  stderr.write(result.stderr);

  exitCode = result.exitCode;
}