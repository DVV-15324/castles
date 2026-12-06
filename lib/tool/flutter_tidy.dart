import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:pub_api_client/pub_api_client.dart';
import 'package:pubspec_yaml/pubspec_yaml.dart';
import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';

const ignoredDirectories = {
  '.git',
  '.dart_tool',
  '.idea',
  '.vscode',
  'build',
  'Pods',
  '.gradle',
};

// Flutter SDK packages and their correct pubspec sections.
const sdkPackages = {
  'flutter': 'dependencies',
  'flutter_localizations': 'dependencies',
  'flutter_web_plugins': 'dependencies',
  'flutter_test': 'dev_dependencies',
  'flutter_driver': 'dev_dependencies',
  'integration_test': 'dev_dependencies',
};

Future<void> main() async {
  final root = Directory.current;
  final pubspecFile = File('${root.path}${Platform.pathSeparator}pubspec.yaml');

  if (!pubspecFile.existsSync()) {
    stderr.writeln('ERROR: pubspec.yaml not found.');
    exitCode = 1;
    return;
  }

  print('Flutter Tidy starting...');

  final sourceFiles = <File>[];
  final productionPackages = <String>{};
  final devPackages = <String>{};
  final sdkImports = <String>{};

  // 1. Scan Dart files.
  _scanDirectory(root, sourceFiles);

  print('Found ${sourceFiles.length} Dart files.');

  // 2. Analyze imports.
  for (final file in sourceFiles) {
    try {
      final source = file.readAsStringSync();

      final parsed = parseString(content: source, path: file.path);

      final isTestFile = _isTestFile(file.path);

      void addPackage(String? uri) {
        if (uri == null || !uri.startsWith('package:')) {
          return;
        }

        final rest = uri.substring('package:'.length);
        final slash = rest.indexOf('/');

        final packageName = slash == -1 ? rest : rest.substring(0, slash);

        if (packageName.isEmpty || packageName == 'sky_engine') {
          return;
        }

        // Handle Flutter SDK packages separately.
        if (sdkPackages.containsKey(packageName)) {
          sdkImports.add(packageName);
          return;
        }

        if (isTestFile) {
          devPackages.add(packageName);
        } else {
          productionPackages.add(packageName);
        }
      }

      for (final directive in parsed.unit.directives) {
        if (directive is ImportDirective) {
          addPackage(directive.uri.stringValue);

          for (final config in directive.configurations) {
            addPackage(config.uri.stringValue);
          }
        } else if (directive is ExportDirective) {
          addPackage(directive.uri.stringValue);

          for (final config in directive.configurations) {
            addPackage(config.uri.stringValue);
          }
        } else if (directive is PartDirective) {
          addPackage(directive.uri.stringValue);
        }
      }
    } catch (error) {
      stderr.writeln('Could not analyze ${file.path}: $error');
    }
  }

  // Production dependencies take precedence.
  devPackages.removeAll(productionPackages);

  // 3. Read pubspec.yaml.
  final pubspecText = pubspecFile.readAsStringSync();

  final currentPubspec = PubspecYaml.loadFromYamlString(pubspecText);

  productionPackages.remove(currentPubspec.name);
  devPackages.remove(currentPubspec.name);

  final existingProduction = currentPubspec.dependencies
      .map((dependency) => dependency.package())
      .toSet();

  final existingDev = currentPubspec.devDependencies
      .map((dependency) => dependency.package())
      .toSet();

  // SDK dependencies already declared in the correct section.
  final missingSdk = <String>{};

  for (final name in sdkImports) {
    final section = sdkPackages[name]!;

    final alreadyDeclared = section == 'dependencies'
        ? existingProduction.contains(name)
        : existingDev.contains(name);

    if (!alreadyDeclared) {
      missingSdk.add(name);
    }
  }

  final missingProduction = productionPackages.difference(existingProduction);

  final missingDev = devPackages.difference({
    ...existingProduction,
    ...existingDev,
  });

  print('Production imports: ${productionPackages.length}');
  print('Test imports: ${devPackages.length}');
  print('Flutter SDK imports: ${sdkImports.length}');

  if (missingProduction.isEmpty && missingDev.isEmpty && missingSdk.isEmpty) {
    print('\nAll dependencies are already declared.');
    return;
  }

  print('\nMissing dependencies:');

  for (final name in missingProduction) {
    print('  [dependencies] $name');
  }

  for (final name in missingDev) {
    print('  [dev_dependencies] $name');
  }

  for (final name in missingSdk) {
    print('  [${sdkPackages[name]}] $name (Flutter SDK)');
  }

  // 4. Prepare YAML editor.
  final editor = YamlEditor(pubspecText);

  // Track sections created during this run.
  final createdSections = <String>{};

  void addToYaml(String section, String name, dynamic value) {
    if (!createdSections.contains(section)) {
      final currentRoot = loadYaml(editor.toString()) as YamlMap;

      if (currentRoot[section] == null) {
        editor.update([section], <String, dynamic>{});
      }

      createdSections.add(section);
    }

    editor.update([section, name], value);
  }

  // 5. Add Flutter SDK packages.
  for (final name in missingSdk.toList()..sort()) {
    final section = sdkPackages[name]!;

    print('\nAdding Flutter SDK package: $name');

    addToYaml(section, name, {'sdk': 'flutter'});

    print('  + $name: sdk flutter');
  }

  // 6. Fetch pub.dev package versions.
  final client = PubClient();

  Future<void> addPackages(Set<String> packages, String section) async {
    for (final name in packages.toList()..sort()) {
      try {
        print('\nFetching $name...');

        final info = await client.packageInfo(name);

        if (info.isDiscontinued == true) {
          print('$name is discontinued. Skipped.');
          continue;
        }

        final version = info.latest.version;
        final constraint = '^$version';

        addToYaml(section, name, constraint);

        print('  + $name: $constraint');
      } catch (error) {
        stderr.writeln('Could not resolve $name: $error');
        exitCode = 1;
      }
    }
  }

  await addPackages(missingProduction, 'dependencies');

  await addPackages(missingDev, 'dev_dependencies');

  // 7. Write pubspec.yaml.
  pubspecFile.writeAsStringSync(editor.toString());

  print('\nUpdated pubspec.yaml');

  // 8. Resolve dependencies.
  print('\nRunning flutter pub get...\n');

  final result = await Process.run(
    'flutter',
    ['pub', 'get'],
    workingDirectory: root.path,
    runInShell: true,
  );

  stdout.write(result.stdout);
  stderr.write(result.stderr);

  if (result.exitCode == 0 && exitCode == 0) {
    print('\nFlutter Tidy completed successfully!');
  } else {
    stderr.writeln('\nFlutter Tidy failed.');
    exitCode = result.exitCode == 0 ? 1 : result.exitCode;
  }
}

void _scanDirectory(Directory directory, List<File> output) {
  if (!directory.existsSync()) return;

  for (final entity in directory.listSync(followLinks: false)) {
    if (entity is Directory) {
      final name = entity.uri.pathSegments
          .where((part) => part.isNotEmpty)
          .last;

      if (ignoredDirectories.contains(name)) continue;

      _scanDirectory(entity, output);
    } else if (entity is File && entity.path.endsWith('.dart')) {
      output.add(entity);
    }
  }
}

bool _isTestFile(String path) {
  final normalized = path.replaceAll('\\', '/');

  return normalized
      .split('/')
      .any((part) => part == 'test' || part == 'integration_test');
}
