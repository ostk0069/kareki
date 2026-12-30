import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/cli_harness.dart';
import '../support/test_workspace.dart';

void main() {
  late TestWorkspace workspace;
  setUp(() {
    workspace = TestWorkspace.fromFixture('cli/analysis_errors_cli/setup');
  });
  tearDown(() => workspace.dispose());

  Future<CliResult> run(List<String> arguments) =>
      runCliInProcess(arguments, workingDirectory: workspace.path);

  for (final mode in <String, List<String>>{
    'normal analysis': [],
    'syntax-only analysis': ['--rule', 'unused_parameter'],
    'doctor': ['doctor'],
  }.entries) {
    test('${mode.key} reports malformed l10n YAML with exit 2', () async {
      final arguments = [...mode.value, '--format', 'json'];
      final result = await run(arguments);
      if (mode.key == 'normal analysis') {
        final executable = await runCliProcess(
          arguments,
          workingDirectory: workspace.path,
        );
        expect(executable.exitCode, result.exitCode);
        expect(executable.stdout, result.stdout);
        // source_span uses prettyUri: the diagnostic may display either
        // a relative or absolute path, depending on the actual VM cwd.
        final displayedInput = p.prettyUri(
          File(p.join(workspace.path, 'l10n.yaml')).uri,
        );
        expect(result.stderr, contains('of $displayedInput:'));
        expect(
          executable.stderr,
          result.stderr.replaceFirst('of $displayedInput:', 'of l10n.yaml:'),
        );
      }
      expect(result.exitCode, 2, reason: result.stderr);
      // Incomplete analysis must not publish a partial/empty findings report.
      expect(result.stdout, isEmpty);
      expect(result.stderr, contains('l10n.yaml'));
      expect(result.stderr, contains('Expected node content'));
      expect(result.stderr, isNot(contains('Unhandled exception')));
    });
  }

  test('malformed l10n YAML cannot overwrite an existing baseline', () async {
    const original = '{"existing": "baseline"}\n';
    workspace.write('baseline.json', original);
    final result = await run([
      '--baseline',
      'baseline.json',
      '--write-baseline',
    ]);
    expect(result.exitCode, 2, reason: result.stderr);
    expect(
      File(p.join(workspace.path, 'baseline.json')).readAsStringSync(),
      original,
    );
  });

  test('help describes packages as a reporting filter', () async {
    final result = await run(['--help']);
    expect(result.exitCode, 0);
    // The argument formatter can wrap either sentence across lines.
    final help = result.stdout.replaceAll(RegExp(r'\s+'), ' ');
    expect(help, contains('Report findings only for these package names'));
    expect(
      help,
      contains(
        'References are still collected across the discovered workspace',
      ),
    );
    expect(help, isNot(contains('Restrict analysis')));
  });
}
