import 'dart:io';
import 'dart:isolate';

Future<void> cmdTidy(List<String> args) async {
   if (args.contains('--help') || args.contains('-h')) {
    _tidyUsage();
    return;
  }
  if (args.isNotEmpty) {
    stderr.writeln('Usage: castles tidy');
    exitCode = 1;
    return;
  }

  final scriptUri = await Isolate.resolvePackageUri(
    Uri.parse('package:castles/tool/flutter_tidy.dart'),
  );

  if (scriptUri == null || !scriptUri.isScheme('file')) {
    stderr.writeln('Cannot locate Flutter Tidy script.');
    exitCode = 1;
    return;
  }

  final script = File.fromUri(scriptUri).path;

  if (!File(script).existsSync()) {
    stderr.writeln('Flutter Tidy script not found: $script');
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
void _tidyUsage() {
  print('''
Usage:
  castles tidy

Description:
  Analyze project imports and synchronize dependencies.

Options:
  -h, --help    Show help
''');
}