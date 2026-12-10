
import 'dart:io';

typedef CliHandler = Future<void> Function(List<String> args);

class CliCommand {
  final String name;
  final String description;
  final CliHandler? handler;
  final List<CliCommand> subcommands;

  CliCommand({
    required this.name,
    required this.description,
    this.handler,
    List<CliCommand>? subcommands,
  }) : subcommands = subcommands ?? [];

  void add(CliCommand command) {
    subcommands.add(command);
  }

  Future<void> run(List<String> args) async {
    if (args.contains('--help') || args.contains('-h')) {
      printHelp();
      return;
    }

    if (subcommands.isNotEmpty) {
      if (args.isEmpty) {
        printHelp();
        throw const CliException('Missing command.');
      }

      final commandName = args.first;

      final command = _findCommand(commandName);

      if (command == null) {
        throw CliException('Unknown command: $commandName');
      }

      await command.run(args.skip(1).toList());
      return;
    }

    if (handler == null) {
      printHelp();
      return;
    }

    await handler!(args);
  }

  CliCommand? _findCommand(String name) {
    for (final command in subcommands) {
      if (command.name == name) {
        return command;
      }
    }

    return null;
  }

  void printHelp() {
    stdout.writeln('$name - $description');

    if (subcommands.isNotEmpty) {
      stdout.writeln('\nCommands:');

      for (final command in subcommands) {
        stdout.writeln(
          '  ${command.name.padRight(12)} ${command.description}',
        );
      }
    }

    stdout.writeln('\nOptions:');
    stdout.writeln('  -h, --help    Show help');
  }
}

class CliException implements Exception {
  final String message;

  const CliException(this.message);

  @override
  String toString() => message;
}
