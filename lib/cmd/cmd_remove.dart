import 'dart:io';

import 'package:path/path.dart' as p;

import '../utils/file_utils.dart';
import '../utils/name_utils.dart';

Future<void> cmdRemove(List<String> args) async {
   if (args.contains('--help') || args.contains('-h')) {
    _removeUsage();
    return;
  }
  if (args.isEmpty || args.first != 'module') {
    throw 'Syntax: castles remove module <name>';
  }
  if (args.length < 2) throw 'Missing module name.';

  final snake = toSnakeCase(args[1]);
  final moduleDir = p.join('lib', 'modules', snake);

  if (!Directory(moduleDir).existsSync()) {
    throw 'Module "$snake" not found at $moduleDir';
  }

  // Confirmation prompt
  stdout.write('Are you sure you want to remove module "$snake"? (yes/no): ');
  final answer = stdin.readLineSync()?.trim().toLowerCase();

  if (answer != 'yes' && answer != 'y') {
    print('\nCancelled. Module "$snake" was not removed.');
    return;
  }

  print('\nRemoving module "$snake"\n');

  deleteDirectory(moduleDir);
  print('Deleted $moduleDir/');

  const modulesPath = 'lib/modules.dart';
  if (removeLinesContaining(modulesPath, "'$snake'")) {
    print('Updated $modulesPath');
  }

  const routesPath = 'lib/routes.dart';

  var changed = false;

  final patterns = [
    "'/$snake'",
    "'$snake'",
    "'modules/$snake/",
    "'${snake}_module.dart'",
    '${toPascalCase(snake)}DetailPage',
    '${toPascalCase(snake)}Module',
  ];

  for (final pattern in patterns) {
    if (removeLinesContaining(routesPath, pattern)) {
      changed = true;
    }
  }

  if (changed) {
    print('Updated $routesPath');
  }
}
void _removeUsage() {
  print('''
Usage:
  castles remove module <name>

Commands:
  module <name>              Remove a module from the project

Options:
  -h, --help       Show help
''');
}