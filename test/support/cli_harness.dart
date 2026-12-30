import 'dart:convert';
import 'dart:io';

import 'package:kareki/src/cli/cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

typedef CliResult = ({int exitCode, String stdout, String stderr});

/// Exercise the real CLI argument parser, analysis and reporters without
/// starting a Dart VM for every case. Never change the process-wide cwd or
/// exitCode; stdout and stderr are scoped to this asynchronous invocation.
Future<CliResult> runCliInProcess(
  List<String> arguments, {
  required String workingDirectory,
}) async {
  final output = _BufferStdout();
  final errors = _BufferStdout();
  final code = await IOOverrides.runZoned(
    () => runCli(arguments, workingDirectory: workingDirectory),
    stdout: () => output,
    stderr: () => errors,
  );
  return (
    exitCode: code,
    stdout: output.buffer.toString(),
    stderr: errors.buffer.toString(),
  );
}

/// CI can compile the real CLI once before tests and reuse its immutable
/// kernel. A configured but missing kernel is an error, not a silent fallback.
String? configuredCliKernel() {
  final path = Platform.environment['KAREKI_TEST_CLI_KERNEL'];
  if (path != null && (!p.isAbsolute(path) || !File(path).existsSync())) {
    throw StateError('Invalid KAREKI_TEST_CLI_KERNEL: $path');
  }
  return path;
}

/// Compile once per suite for cases that must use separate Dart VMs. The suite
/// owns the output directory and removes it in tearDownAll.
Future<String> compileCliKernel(Directory directory) async {
  final kernel = p.join(directory.path, 'kareki.dill');
  final result = await Process.run(Platform.resolvedExecutable, [
    'compile',
    'kernel',
    p.join(Directory.current.path, 'bin', 'kareki.dart'),
    '-o',
    kernel,
  ]);
  if (result.exitCode != 0) {
    throw StateError('CLI kernel compilation failed: ${result.stderr}');
  }
  return kernel;
}

/// For integration cases that need the actual executable, OS exit status or
/// working directory. Kill the subprocess before workspace cleanup on timeout.
Future<CliResult> runCliProcess(
  List<String> arguments, {
  required String workingDirectory,
  String? kernelPath,
}) async {
  final packageRoot = Directory.current.path;
  final kernel = kernelPath ?? configuredCliKernel();
  final process = await Process.start(Platform.resolvedExecutable, [
    if (kernel == null) ...[
      '--packages=${p.join(packageRoot, '.dart_tool', 'package_config.json')}',
      p.join(packageRoot, 'bin', 'kareki.dart'),
    ] else
      kernel,
    ...arguments,
  ], workingDirectory: workingDirectory);
  addTearDown(() async {
    process.kill();
    await process.exitCode;
  });
  final output = process.stdout.transform(utf8.decoder).join();
  final errors = process.stderr.transform(utf8.decoder).join();
  final code = await process.exitCode;
  return (exitCode: code, stdout: await output, stderr: await errors);
}

// Only the text-writing surface used by the CLI is supported. Unexpected I/O
// operations throw rather than silently losing output.
class _BufferStdout implements Stdout {
  final buffer = StringBuffer();

  @override
  void write(Object? object) => buffer.write(object);

  @override
  void writeln([Object? object = '']) => buffer.writeln(object);

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      buffer.writeAll(objects, separator);

  @override
  void writeCharCode(int charCode) => buffer.writeCharCode(charCode);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
