import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../utils/file_utils.dart';
import '../utils/name_utils.dart';
import '../utils/github_utils.dart';

Future<void> cmdLink(List<String> args) async {
  if (args.isEmpty || args.first != 'module') {
    throw 'Syntax:\n'
        '  castles link module <name>\n'
        '  castles link module <name> <github-repo-url>';
  }

  if (args.length < 2) throw 'Missing module name.';

  if (!File('lib/modules.dart').existsSync() ||
      !File('lib/routes.dart').existsSync()) {
    throw 'Project not initialized. Run `castles init` first.';
  }

  final moduleInput = args[1];

  if (!isValidModuleName(moduleInput)) {
    throw 'Invalid module name: "$moduleInput".';
  }

  final snake = toSnakeCase(moduleInput);
  final className = '${toPascalCase(snake)}Module';
  final moduleDir = p.join('lib', 'modules', snake);

  String? repoUrl;

  if (args.length >= 3) {
    if (!isGitHubUrl(args[2])) {
      throw 'Invalid repo URL: "${args[2]}".';
    }
    repoUrl = args[2];
  }

  String? sourcePackage;

  // Download module from GitHub if it does not exist locally.
  if (repoUrl != null && !Directory(moduleDir).existsSync()) {
    final repoInfo = parseRepoUrl(repoUrl);

    print(
      'Searching for module "$snake" '
      'in ${repoInfo.user}/${repoInfo.repo}...\n',
    );

    late String path;
    late GitHubRepoInfo chosenRepo;

    try {
      final found = await findModulePathInRepo(repoInfo, snake);
      chosenRepo = found.repo;
      path = found.path;
    } catch (e) {
      print('$e\n');
      print('Modules available in the repo:');
      print(await listModulesInRepo(repoInfo));
      rethrow;
    }

    print('Found: $path (branch ${chosenRepo.branch})');

    sourcePackage = await downloadModuleFromGitHub(
      GitHubModuleInfo(
        repoUrl: chosenRepo.repoUrl,
        branch: chosenRepo.branch,
        path: path,
        moduleName: snake,
      ),
      moduleDir,
    );

    _saveSourcePackage(moduleDir, sourcePackage);

    print('Downloaded to $moduleDir\n');
  }

  // Local link: read source package name saved during download.
  sourcePackage ??= _readSourcePackage(moduleDir);

  // Validate module files before modifying imports.
  final moduleFile = File(p.join(moduleDir, '${snake}_module.dart'));
  final detailFile = File(p.join(moduleDir, 'layouts', 'detail_page.dart'));

  if (!moduleFile.existsSync()) {
    throw 'Could not find ${moduleFile.path}.\n'
        'Create or download the module first.';
  }

  if (!detailFile.existsSync()) {
    throw 'Could not find ${detailFile.path}.';
  }

  _replacePackageName(moduleDir, sourcePackage: sourcePackage);

  // Link module locally.
  _linkLocal(snake, className, moduleDir);
}

void _linkLocal(String snake, String className, String moduleDir) {
  final moduleFile = p.join(moduleDir, '${snake}_module.dart');
  final detailFile = p.join(moduleDir, 'layouts', 'detail_page.dart');

  if (!File(moduleFile).existsSync()) {
    throw 'Could not find $moduleFile.\n'
        'Create or download the module first.';
  }

  if (!File(detailFile).existsSync()) {
    throw 'Could not find $detailFile.';
  }

  print('Linking module "$snake"\n');

  // Register in modules.dart.
  const modulesPath = 'lib/modules.dart';

  final moduleRegistered = insertAfterMarker(
    modulesPath,
    'const List<String> registeredModules',
    "  '$snake',",
  );

  print(
    moduleRegistered
        ? 'Updated $modulesPath'
        : '  · $modulesPath already contains "$snake"',
  );

  // Register imports and routes.
  const routesPath = 'lib/routes.dart';

  final importPath = p.posix.join('modules', snake);

  final moduleImport = "import '$importPath/${snake}_module.dart';";

  final detailImport = "import '$importPath/layouts/detail_page.dart';";

  final routeLine = "  '/$snake': (context) => const $className(),";

  final detailRouteLine =
      "  '$snake': (id) => "
      '${toPascalCase(snake)}DetailPage(id: id),';

  var changed = false;

  if (insertAfterMarker(
    routesPath,
    "import 'package:flutter/material.dart';",
    moduleImport,
  )) {
    changed = true;
  }

  if (insertAfterMarker(routesPath, moduleImport, detailImport)) {
    changed = true;
  }

  if (insertAfterMarker(
    routesPath,
    'final Map<String, WidgetBuilder> appRoutes',
    routeLine,
  )) {
    changed = true;
  }

  if (insertAfterMarker(
    routesPath,
    'final Map<String, Widget Function(String id)> detailRoutes',
    detailRouteLine,
  )) {
    changed = true;
  }

  print(
    changed
        ? 'Updated $routesPath'
        : '  · $routesPath already contains "$snake"',
  );

  print('\nDone.');
}

String _detectPackageName(String pubspecPath) {
  final file = File(pubspecPath);

  if (!file.existsSync()) {
    throw 'Could not find $pubspecPath';
  }

  for (final line in file.readAsLinesSync()) {
    final match = RegExp(r'^name:\s*([a-zA-Z0-9_]+)').firstMatch(line);

    if (match != null) {
      return match.group(1)!;
    }
  }

  throw 'Could not detect package name in $pubspecPath';
}

void _replacePackageName(String moduleDir, {required String sourcePackage}) {
  final appName = _detectPackageName('pubspec.yaml');

  if (sourcePackage == appName) return;

  final directory = Directory(moduleDir);

  for (final entity in directory.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) {
      continue;
    }

    final content = entity.readAsStringSync();

    final updated = content.replaceAll(
      'package:$sourcePackage/',
      'package:$appName/',
    );

    if (content != updated) {
      entity.writeAsStringSync(updated);
      print('Updated imports: ${entity.path}');
    }
  }
}

String _metadataPath(String moduleDir) {
  return p.join(moduleDir, '.castles_module.json');
}

void _saveSourcePackage(String moduleDir, String sourcePackage) {
  final file = File(_metadataPath(moduleDir));

  file.writeAsStringSync(jsonEncode({'sourcePackage': sourcePackage}));
}

String _readSourcePackage(String moduleDir) {
  final file = File(_metadataPath(moduleDir));

  if (!file.existsSync()) {
    throw 'Could not find module metadata: ${file.path}\n'
        'This module may have been added before package metadata '
        'was supported. Re-download it from GitHub first.';
  }

  final data = jsonDecode(file.readAsStringSync());

  final sourcePackage = data['sourcePackage'];

  if (sourcePackage is! String || sourcePackage.isEmpty) {
    throw 'Invalid sourcePackage in ${file.path}';
  }

  return sourcePackage;
}
