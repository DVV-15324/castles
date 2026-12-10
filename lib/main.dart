
import 'dart:io';
import 'package:castles/cmd/cli_command.dart';
import 'cmd/cmd_add.dart';
import 'cmd/cmd_init.dart';
import 'cmd/cmd_link.dart';
import 'cmd/cmd_remove.dart';
import 'cmd/cmd_tidy.dart';

final rootCommand = CliCommand(
  name: 'castles',
  description: 'Flutter frontend development toolkit',
  subcommands: [
    CliCommand(
      name: 'init',
      description: 'Initialize module structure',
      handler: cmdInit,
    ),
    CliCommand(
      name: 'tidy',
      description: 'Analyze imports and synchronize dependencies',
      handler: cmdTidy,
    ),
    CliCommand(
      name: 'add',
      description: 'Create and register a new module',
      handler: cmdAdd,
    ),
    CliCommand(
      name: 'link',
      description: 'Link a module from local or remote source',
      handler: cmdLink,
    ),
    CliCommand(
      name: 'remove',
      description: 'Remove a module from the project',
      handler: cmdRemove,
    ),
  ],
);

Future<void> main(List<String> args) async {
  try {
    if (args.isEmpty) {
      rootCommand.printHelp();
      exitCode = 1;
      return;
    }

    await rootCommand.run(args);
  } on CliException catch (e) {
    stderr.writeln('Error: ${e.message}');
    stderr.writeln('Run "castles --help" for usage.');
    exitCode = 2;
  } on FormatException catch (e) {
    stderr.writeln('Error: ${e.message}');
    exitCode = 2;
  } catch (e) {
    stderr.writeln('Unexpected error: $e');
    exitCode = 1;
  }
}
