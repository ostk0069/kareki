// Representative integration cases start fresh Dart VMs; detailed failure
// and baseline cases exercise the same CLI in process with captured output.
// Shared CI runners need more than the default 30 seconds for multi-run cases.
@Timeout(Duration(minutes: 2))
library;

import 'dart:convert';
import 'dart:io';

import 'package:kareki/kareki.dart';
import 'package:kareki/src/doctor/doctor_finding.dart';
import 'package:kareki/src/doctor/doctor_runner.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/cli_harness.dart';
import '../support/l10n_workspace.dart';
import '../support/test_workspace.dart';

void main() {
  late TestWorkspace workspace;
  Directory? kernelDirectory;
  late String kernelPath;

  setUpAll(() async {
    final configured = configuredCliKernel();
    if (configured != null) {
      kernelPath = configured;
    } else {
      final directory = kernelDirectory = Directory.systemTemp.createTempSync(
        'kareki_cli_kernel_',
      );
      kernelPath = await compileCliKernel(directory);
    }
  });
  tearDownAll(() => kernelDirectory?.deleteSync(recursive: true));

  setUp(() {
    workspace = TestWorkspace.create('kareki_l10n_cli_');
    writeL10n(workspace);
  });
  tearDown(() => workspace.dispose());

  Future<CliResult> run(List<String> arguments) => runCliProcess(
    arguments,
    workingDirectory: workspace.path,
    kernelPath: kernelPath,
  );

  Future<CliResult> runInProcess(List<String> arguments) =>
      runCliInProcess(arguments, workingDirectory: workspace.path);

  test('rule filtering, JSON locations and CLI exit codes 0/1', () async {
    final result = await run(['--rule', 'unused_l10n', '--format', 'json']);
    expect(result.exitCode, 1, reason: result.stderr);
    final json = jsonDecode(result.stdout) as Map<String, dynamic>;
    final findings = (json['findings'] as List).cast<Map<String, dynamic>>();
    expect(findings, hasLength(2));
    expect(findings.map((f) => f['ruleId']).toSet(), {'unused_l10n'});
    expect(findings.map((f) => f['file']).toSet(), {'lib/l10n/app_en.arb'});
    final text = await runInProcess(['--rule', 'unused_l10n']);
    expect(text.stdout, contains('[unused_l10n] lib/l10n/app_en.arb:1:'));
    workspace.write('kareki-config.yaml', 'exclude:\n  names: [used, dead]\n');
    expect((await run(['--rule', 'unused_l10n'])).exitCode, 0);
  });

  test(r'accepts ARB keys starting with or containing $', () async {
    writeL10n(
      workspace,
      messages: const {r'$cardTitle': 'Title', r'card$Dead': 'Dead'},
    );
    workspace.applyFixture(
      'cli/unused_l10n_cli/accepts_arb_keys_starting_with_or_containing',
    );
    final result = await runInProcess([
      '--rule',
      'unused_l10n',
      '--format',
      'json',
    ]);
    expect(result.exitCode, 1, reason: result.stderr);
    final json = jsonDecode(result.stdout) as Map<String, dynamic>;
    final findings = (json['findings'] as List).cast<Map<String, dynamic>>();
    expect(findings, hasLength(1));
    expect(findings.single['message'], contains(r'card$Dead'));
  });

  test('baseline suppresses keys and doctor detects stale entries', () async {
    final written = await runInProcess([
      '--rule',
      'unused_l10n',
      '--baseline',
      'baseline.json',
      '--write-baseline',
    ]);
    expect(written.exitCode, 0, reason: written.stderr);
    expect(
      (await runInProcess([
        '--rule',
        'unused_l10n',
        '--baseline',
        'baseline.json',
      ])).exitCode,
      0,
    );
    workspace.applyFixture(
      'cli/unused_l10n_cli/baseline_suppresses_keys_and_doctor_detects_stale',
    );
    workspace.write('kareki-config.yaml', 'baseline: baseline.json\n');
    final doctor = await DoctorRunner().run(
      DoctorRequest(
        rootPath: workspace.path,
        config: KarekiConfig.load(workspace.path),
      ),
    );
    expect(
      doctor.findings.where(
        (f) => f.kind == DoctorIssueKind.unusedBaselineEntry,
      ),
      hasLength(1),
    );
  });

  for (final failure in [
    'missing-output',
    'bad-arb',
    'stale-api',
    'missing-bootstrap',
  ]) {
    test(
      '$failure returns 2 and cannot publish or overwrite baseline',
      () async {
        switch (failure) {
          case 'missing-output':
            File(
              p.join(workspace.path, 'lib/l10n/app_localizations.dart'),
            ).deleteSync();
          case 'bad-arb':
            workspace.write('lib/l10n/app_en.arb', '{');
          case 'stale-api':
            workspace.write('lib/l10n/app_en.arb', '{"newKey":"New"}');
          case 'missing-bootstrap':
            Directory(
              p.join(workspace.path, '.dart_tool'),
            ).deleteSync(recursive: true);
        }
        const original = '{"version":1,"findings":[]}\n';
        workspace.write('baseline.json', original);
        // Keep a real exit-2 subprocess; the other failure variants exercise
        // the same error boundary without recompiling the CLI each time.
        final result =
            await (failure == 'missing-output' ? run : runInProcess)([
              '--rule',
              'unused_l10n',
              '--format',
              'json',
              '--baseline',
              'baseline.json',
              '--write-baseline',
            ]);
        expect(result.exitCode, 2, reason: result.stderr);
        expect(result.stdout, isEmpty);
        expect(result.stderr, contains('kareki:'));
        expect(result.stderr, isNot(contains('Unhandled exception')));
        expect(
          File(p.join(workspace.path, 'baseline.json')).readAsStringSync(),
          original,
        );
        File(p.join(workspace.path, 'baseline.json')).deleteSync();
        expect(
          (await runInProcess([
            '--rule',
            'unused_l10n',
            '--baseline',
            'baseline.json',
            '--write-baseline',
          ])).exitCode,
          2,
        );
        expect(
          File(p.join(workspace.path, 'baseline.json')).existsSync(),
          isFalse,
        );
      },
    );
  }

  test(
    'doctor recognizes ARB excludes and live/stale key name suppressions',
    () async {
      workspace.write(
        'kareki-config.yaml',
        'exclude:\n  names: [dead, ghost]\n  files: ["**/app_en.arb"]\n',
      );
      final excluded = await DoctorRunner().run(
        DoctorRequest(
          rootPath: workspace.path,
          config: KarekiConfig.load(workspace.path),
        ),
      );
      expect(
        excluded.findings.where((f) => f.kind == DoctorIssueKind.unusedExclude),
        isEmpty,
      );
      workspace.write(
        'kareki-config.yaml',
        'exclude:\n  names: [dead, ghost]\n',
      );
      final result = await DoctorRunner().run(
        DoctorRequest(
          rootPath: workspace.path,
          config: KarekiConfig.load(workspace.path),
        ),
      );
      expect(
        result.findings
            .where((f) => f.kind == DoctorIssueKind.unusedExcludeName)
            .map((f) => f.subject),
        ['ghost'],
      );
    },
  );

  test('unknown key usage cannot create or overwrite a baseline', () async {
    workspace.applyFixture(
      'cli/unused_l10n_cli/unknown_key_usage_cannot_create_or_overwrite_a_baseline',
    );
    const original = '{"version":1,"findings":[]}\n';
    workspace.write('baseline.json', original);
    for (final existing in [true, false]) {
      if (!existing) File(p.join(workspace.path, 'baseline.json')).deleteSync();
      final result = await (existing ? run : runInProcess)([
        '--rule',
        'unused_l10n',
        '--baseline',
        'baseline.json',
        '--write-baseline',
      ]);
      expect(result.exitCode, 2, reason: result.stderr);
      expect(result.stderr, contains('1 used, 0 unused, 1 unknown'));
      expect(result.stderr, contains('cannot write baseline'));
      expect(result.stdout, isEmpty);
      final baseline = File(p.join(workspace.path, 'baseline.json'));
      expect(baseline.existsSync(), existing);
      if (existing) expect(baseline.readAsStringSync(), original);
    }
  });

  test(
    'baseline protection depends on unknown keys, not warning presence alone',
    () async {
      const imports = "import 'l10n/app_localizations.dart';\n";
      workspace.write(
        'lib/main.dart',
        '${imports}void main() { print(AppLocalizations.of(Object())); }',
      );
      const original = '{"version":1,"findings":[]}\n';
      workspace.write('baseline.json', original);
      final args = [
        '--root',
        workspace.path,
        '--rule',
        'unused_l10n',
        '--baseline',
        'baseline.json',
        '--write-baseline',
      ];
      expect((await runInProcess(args)).exitCode, 2);
      expect(
        File(p.join(workspace.path, 'baseline.json')).readAsStringSync(),
        original,
      );
      workspace.write(
        'lib/main.dart',
        '${imports}void main() { final value = AppLocalizations.of(Object()); print(value.used); print(value.dead); print(value); }',
      );
      expect((await runInProcess(args)).exitCode, 0);
      final baseline = Baseline.load(p.join(workspace.path, 'baseline.json'));
      expect(baseline, isNotNull);
    },
  );

  test('doctor skips semantic cleanup after uncertain l10n access', () async {
    workspace.write('kareki-config.yaml', 'exclude:\n  names: [ghost]\n');
    workspace.applyFixture(
      'cli/unused_l10n_cli/doctor_skips_semantic_cleanup_after_uncertain_l10n',
    );
    final result = await run(['doctor', '--format', 'json']);
    expect(result.exitCode, 2, reason: result.stderr);
    expect(result.stderr, contains('Semantic doctor checks skipped'));
    expect(result.stdout, isNot(contains(DoctorIssueKind.unusedExcludeName)));
  });
  test(
    'doctor distinguishes live declaration-name exclusions from stale names',
    () async {
      workspace.applyFixture(
        'cli/unused_l10n_cli/doctor_distinguishes_live_declaration_name_exclusions',
      );
      workspace.write(
        'kareki-config.yaml',
        'exclude:\n  names: [deadFunction, ghost]\n',
      );
      final result = await DoctorRunner().run(
        DoctorRequest(
          rootPath: workspace.path,
          config: KarekiConfig.load(workspace.path),
        ),
      );
      expect(
        result.findings
            .where((f) => f.kind == DoctorIssueKind.unusedExcludeName)
            .map((f) => f.subject),
        ['ghost'],
      );
    },
  );
}
