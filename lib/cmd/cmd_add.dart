import 'dart:io';
import 'package:path/path.dart' as p;
import '../utils/file_utils.dart';
import '../utils/name_utils.dart';
import '../utils/template_loader.dart';

Future<void> cmdAdd(List<String> args) async {
  if (args.contains('--help') || args.contains('-h')) {
    _addUsage();
    return;
  }
  if (args.isEmpty || args.first != 'module') {
    throw 'Syntax: castles add module <name>';
  }
  if (args.length < 2) throw 'Missing module name.';
  if (!File('lib/modules.dart').existsSync() ||
      !File('lib/routes.dart').existsSync()) {
    throw 'Project not initialized. Run `castles init` first.';
  }
  final raw = args[1];
  if (!isValidModuleName(raw)) {
    throw 'Invalid module name: "$raw".';
  }
  final snake = toSnakeCase(raw);
  final className = '${toPascalCase(raw)}Module';
  final moduleDir = p.join('lib', 'modules', snake);
  if (Directory(moduleDir).existsSync()) {
    throw 'Module "$snake" already exists at $moduleDir';
  }
  final tpl = TemplateLoader();
  final appName = _detectAppName();
  final vars = {
    'appName': appName,
    'moduleName': snake,
    'snakeName': snake,
    'className': className,
    'modelName': toPascalCase(raw),
    'titleName': toPascalCase(raw),
  };
  print('Creating module "$snake"\n');
  for (final sub in ['api', 'components', 'layouts']) {
    Directory(p.join(moduleDir, sub)).createSync(recursive: true);
    print('$moduleDir/$sub/');
  }
  _write(
    p.join(moduleDir, '${snake}_module.dart'),
    tpl.render('module/module.dart.tmpl', vars),
  );
  _write(
    p.join(moduleDir, 'controller.dart'),
    tpl.render('module/controller.dart.tmpl', vars),
  );
  _write(
    p.join(moduleDir, 'api', 'model.dart'),
    tpl.render('module/api/model.dart.tmpl', vars),
  );
  _write(
    p.join(moduleDir, 'api', 'api.dart'),
    tpl.render('module/api/api.dart.tmpl', vars),
  );
  _write(
    p.join(moduleDir, 'components', 'components.dart'),
    tpl.render('module/components/components.dart.tmpl', vars),
  );
  _write(
    p.join(moduleDir, 'components', 'item_card.dart'),
    tpl.render('module/components/item_card.dart.tmpl', vars),
  );
  _write(
    p.join(moduleDir, 'layouts', 'detail_page.dart'),
    tpl.render('module/layouts/detail_page.dart.tmpl', vars),
  );
  _write(
    p.join(moduleDir, 'layouts', 'layouts.dart'),
    tpl.render('module/layouts/layouts.dart.tmpl', vars),
  );
  _write(
    p.join(moduleDir, 'layouts', 'list_page.dart'),
    tpl.render('module/layouts/list_page.dart.tmpl', vars),
  );
  _registerInModules(snake);
  _registerInRoutes(snake, className, moduleDir);
  print('\nDone. Run `flutter run` to view.');
}

void _write(String path, String content) {
  final existed = writeFile(path, content);
  print('${existed ? "Overwrote" : "Created"} $path');
}

void _registerInModules(String snake) {
  const path = 'lib/modules.dart';
  if (insertAfterMarker(
    path,
    'const List<String> registeredModules',
    "  '$snake',",
  )) {
    print('Updated $path');
  } else {
    print('Could not register "$snake" in $path (marker not found).');
  }
}

void _registerInRoutes(
  String snake,
  String className,
  String moduleDir,
) {
  const path = 'lib/routes.dart';
  final importPath = p.posix.join('modules', snake);
  final moduleImport =
      "import '$importPath/${snake}_module.dart';";
  final detailImport =
      "import '$importPath/layouts/detail_page.dart';";
  final routeLine =
      "  '/$snake': (context) => const $className(),";
  final detailRouteLine =
      "  '$snake': (id) => ${toPascalCase(snake)}DetailPage(id: id),";
  var changed = false;
  if (insertAfterMarker(
    path,
    "import 'package:flutter/material.dart';",
    moduleImport,
  )) {
    changed = true;
  }
  if (insertAfterMarker(
    path,
    moduleImport,
    detailImport,
  )) {
    changed = true;
  }
  if (insertAfterMarker(
    path,
    'final Map<String, WidgetBuilder> appRoutes',
    routeLine,
  )) {
    changed = true;
  }
  if (insertAfterMarker(
    path,
    'final Map<String, Widget Function(String id)> detailRoutes',
    detailRouteLine,
  )) {
    changed = true;
  }
  if (changed) {
    print('Updated $path');
  } else {
    print('Could not register "$snake" in $path.');
  }
}

String _detectAppName() {
  for (final line in File('pubspec.yaml').readAsLinesSync()) {
    if (line.startsWith('name:')) {
      return line.substring(5).trim();
    }
  }
  return 'app';
}

void _addUsage() {
  print('''
Usage:
  castles add module <name>

Commands:
  module <name>    Create a new module and register it.

Options:
  -h, --help       Show help
''');
}