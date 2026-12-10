import 'dart:io';

import '../utils/file_utils.dart';
import '../utils/template_loader.dart';

Future<void> cmdInit(List<String> args) async {
  if (args.contains('--help') || args.contains('-h')) {
    _initUsage();
    return;
  }
  await addInternetPermission();
  if (!File('pubspec.yaml').existsSync()) {
    throw 'pubspec.yaml not found. Run from the Flutter project root.';
  }
  if (!Directory('lib').existsSync()) {
    throw 'lib/ directory not found.';
  }
  final appName = args.isNotEmpty ? args.first : _detectAppName();
  final tpl = TemplateLoader();
  final vars = {'appName': appName};
  print('Initializing castles for "$appName"\n');
  Directory('lib/modules').createSync(recursive: true);
  print('lib/modules/');
  _write('lib/main.dart', tpl.render('template/main.dart.tmpl', vars));
  _write(
    'lib/compose.dart',
    tpl.render('template/routes/compose.dart.tmpl', vars),
  );
  _write(
    'lib/modules.dart',
    tpl.render('template/routes/modules.dart.tmpl', vars),
  );
  _write(
    'lib/routes.dart',
    tpl.render('template/routes/routes.dart.tmpl', vars),
  );
  _write(
    'lib/shared/app_response.dart',
    tpl.render('template/shared/app_response.dart.tmpl', vars),
  );
  _write(
    'lib/shared/http_adapter_stub.dart',
    tpl.render('template/shared/http_adapter_stub.dart.tmpl', vars),
  );
  _write(
    'lib/shared/http_adapter_web.dart',
    tpl.render('template/shared/http_adapter_web.dart.tmpl', vars),
  );
  _write(
    'lib/shared/http_adapter.dart',
    tpl.render('template/shared/http_adapter.dart.tmpl', vars),
  );
  _write(
    'lib/shared/http_client.dart',
    tpl.render('template/shared/http_client.dart.tmpl', vars),
  );
  print('\n Done. Next step: castles add module <name>');
}
String _detectAppName() {
  for (final line in File('pubspec.yaml').readAsLinesSync()) {
    if (line.startsWith('name:')) return line.substring(5).trim();
  }
  return 'app';
}
void _write(String path, String content) {
  final existed = writeFile(path, content);
  print('${existed ? "Overwrote" : "Created"} $path');
}

Future<void> addInternetPermission() async {
  final file = File('android/app/src/main/AndroidManifest.xml');
  if (!file.existsSync()) {
    print('AndroidManifest.xml not found');
    return;
  }
  var content = await file.readAsString();

  const permission =
      '<uses-permission android:name="android.permission.INTERNET" />';

  if (content.contains('android.permission.INTERNET')) {
    print('Internet permission already exists.');
    return;
  }
  content = content.replaceFirst('<manifest', '<manifest');
  final applicationIndex = content.indexOf('<application');
  if (applicationIndex == -1) {
    print('Cannot find application tag.');
    return;
  }
  final lineStart = content.lastIndexOf('\n', applicationIndex) + 1;
  final indent = content.substring(lineStart, applicationIndex);
  content = content.replaceRange(lineStart, lineStart, '$indent$permission\n');
  await file.writeAsString(content);
  print('Internet permission added successfully!');
}
void _initUsage() {
  print('''
Usage:
  castles tidy

Description:
  Analyze project imports and synchronize dependencies.

Options:
  -h, --help    Show help
''');
}