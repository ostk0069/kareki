import 'dart:convert';

import 'package:test/test.dart';

import '../support/cli_harness.dart';
import '../support/test_workspace.dart';

void main() {
  TestWorkspace fixture({String? variant}) {
    final workspace = TestWorkspace.fromFixture(
      'cli/doctor/minimal_app',
      variant: variant,
    );
    addTearDown(workspace.dispose);
    return workspace;
  }

  Future<CliResult> runDoctor(TestWorkspace workspace, List<String> args) =>
      runCliInProcess(['doctor', ...args], workingDirectory: workspace.path);

  test('exits 0 and prints "healthy" on a clean config', () async {
    final r = await runDoctor(fixture(), []);
    expect(r.exitCode, 0, reason: 'stdout: ${r.stdout}\nstderr: ${r.stderr}');
    expect(r.stdout, contains('healthy'));
  });

  test(
    'exits 1 and reports the dead glob when exclude.files is stale',
    () async {
      final r = await runDoctor(fixture(variant: 'stale_exclude'), []);
      expect(r.exitCode, 1);
      expect(r.stdout, contains('unused-exclude'));
      expect(r.stdout, contains('**/*.legacy.dart'));
    },
  );

  test('--format json emits machine-readable output', () async {
    final workspace = fixture(variant: 'missing_package');
    final r = await runDoctor(workspace, ['--format', 'json']);
    expect(r.exitCode, 1);
    final executable = await runCliProcess([
      'doctor',
      '--format',
      'json',
    ], workingDirectory: workspace.path);
    expect(executable.exitCode, r.exitCode);
    expect(executable.stderr, r.stderr);
    expect(jsonDecode(executable.stdout), jsonDecode(r.stdout));
    final decoded = jsonDecode(r.stdout) as Map<String, dynamic>;
    expect(decoded['tool'], 'kareki-doctor');
    final findings = decoded['findings'] as List;
    expect(findings, hasLength(1));
    expect((findings.first as Map)['kind'], 'unused-ignore-package');
    expect((findings.first as Map)['subject'], 'missing_pkg');
  });
}
