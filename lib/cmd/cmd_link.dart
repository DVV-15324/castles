import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../utils/file_utils.dart';
import '../utils/name_utils.dart';
import '../utils/github_utils.dart';


Future<void> cmdLink(List<String> args) async {
    if (args.contains('--help') || args.contains('-h')) {
    _linkUsage();
    return;
  }
  if (args.isEmpty || args.first != 'module') {
    throw 'Syntax:\n'
        '  castles link module <name>\n'
        '  castles link module <name> --path <local-path>\n'
        '  castles link module <name> --repo <github-repo-url>';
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
  String? localPath;

  if (args.length > 2) {
    if (args.length != 4) {
      throw 'Invalid arguments.';
    }

    final option = args[2];
    final value = args[3];

    if (option == '--path') {
      localPath = p.normalize(p.absolute(value));

      if (!Directory(localPath).existsSync()) {
        throw 'Local module directory does not exist: $localPath';
      }
    } else if (option == '--repo') {
      if (!isGitHubUrl(value)) {
        throw 'Invalid repo URL: "$value".';
      }

      repoUrl = value;
    } else {
      throw 'Unknown option: $option';
    }
  }

  String? sourcePackage;

  // Local path import.
  if (localPath != null) {
    final sourcePubspec = File(
      p.join(localPath, 'pubspec.yaml'),
    );

    if (!sourcePubspec.existsSync()) {
      throw 'Could not find pubspec.yaml in $localPath';
    }

    sourcePackage = _detectPackageName(sourcePubspec.path);

    final sourceModuleFile = File(
      p.join(localPath, 'lib', 'modules', snake,
          '${snake}_module.dart'),
    );

    final sourceDetailFile = File(
      p.join(localPath, 'lib', 'modules', snake,
          'layouts', 'detail_page.dart'),
    );

    if (!sourceModuleFile.existsSync()) {
      throw 'Could not find module file: ${sourceModuleFile.path}';
    }

    if (!sourceDetailFile.existsSync()) {
      throw 'Could not find detail page: ${sourceDetailFile.path}';
    }

    // Copy module into current Flutter project.
    final destination = Directory(moduleDir);

    if (destination.existsSync()) {
      destination.deleteSync(recursive: true);
    }

    destination.createSync(recursive: true);

    _copyDirectory(
      Directory(p.join(localPath, 'lib', 'modules', snake)),
      destination,
    );

    _saveSourcePackage(moduleDir, sourcePackage);

    print('Copied module from $localPath');
  }

  // GitHub download.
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

  // Existing local module.
  sourcePackage ??= _readSourcePackage(moduleDir);

  final moduleFile = File(
    p.join(moduleDir, '${snake}_module.dart'),
  );

  final detailFile = File(
    p.join(moduleDir, 'layouts', 'detail_page.dart'),
  );

  if (!moduleFile.existsSync()) {
    throw 'Could not find ${moduleFile.path}.';
  }

  if (!detailFile.existsSync()) {
    throw 'Could not find ${detailFile.path}.';
  }

  _replacePackageName(
    moduleDir,
    sourcePackage: sourcePackage,
  );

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

void _copyDirectory(Directory source, Directory destination) {
  if (!source.existsSync()) {
    throw 'Source directory does not exist: ${source.path}';
  }

  destination.createSync(recursive: true);

  for (final entity in source.listSync()) {
    final newPath = p.join(
      destination.path,
      p.basename(entity.path),
    );

    if (entity is Directory) {
      _copyDirectory(entity, Directory(newPath));
    } else if (entity is File) {
      entity.copySync(newPath);
    }
  }
}
void _linkUsage() {
  print('''
Usage:
  castles link module <name> --path <local-path>
  castles link module <name> --repo <github-repo-url>

Options:
  --path <local-path>          Link module from local directory
  --repo <github-repo-url>    Link module from GitHub repository
  -h, --help                  Show help

Examples:
  castles link module auth --path ../modules/auth
  castles link module auth --repo https://github.com/user/auth.git
''');
}
