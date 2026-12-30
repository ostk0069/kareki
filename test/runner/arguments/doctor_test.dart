import 'dart:io';

import 'package:kareki/kareki.dart';
import 'package:kareki/src/cli/cli.dart';
import 'package:kareki/src/cli/doctor_cli.dart';
import 'package:kareki/src/doctor/doctor_finding.dart';
import 'package:kareki/src/doctor/doctor_runner.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'scenario.dart';

void main() {
  final scenario = ArgumentScenario();

  test(
    'doctor uses resolved findings for parameter exclusions, directives and baseline staleness',
    () async {
      scenario.source('''
class A { void save({int? value}) { print(value); } }
class B { void save({int? value}) { print(value); } }
''', 'A().save(value: 1); B().save();');
      final findings = (await scenario.analyze()).findings;
      Baseline.write(
        p.join(scenario.workspace.path, 'baseline.json'),
        findings,
        rootPath: scenario.workspace.path,
      );
      scenario.workspace.write(
        'kareki-config.yaml',
        'baseline: baseline.json\n',
      );
      var result = await DoctorRunner().analyze(scenario.doctorRequest());
      expect(result.findings, isEmpty);
      expect(result.analysisWarnings, isEmpty);
      scenario.workspace.write(
        'kareki-config.yaml',
        'exclude:\n  parameter_names: [value, nonexistent]\n',
      );
      result = await DoctorRunner().analyze(scenario.doctorRequest());
      expect(result.findings.map((f) => f.subject), ['nonexistent']);
      scenario.workspace.write('kareki-config.yaml', '');
      scenario.workspace.applyFixture(
        'runner/resolved_arguments/doctor_uses_resolved_findings_for_parameter_exclusions',
      );
      expect(
        (await DoctorRunner().analyze(scenario.doctorRequest())).findings,
        isEmpty,
      );
    },
  );

  test(
    'doctor warns and skips semantic cleanup when usage is uncertain',
    () async {
      scenario.source(
        'void callback({int? value}) { print(value); }',
        'final f = callback; f();',
      );
      scenario.workspace.write(
        'kareki-config.yaml',
        'exclude:\n  parameter_names: [nonexistent]\n  files: [missing.g.dart]\n',
      );
      final result = await DoctorRunner().analyze(scenario.doctorRequest());
      expect(result.findings.map((f) => f.kind), [
        DoctorIssueKind.unusedExclude,
      ]);
      expect(
        result.analysisWarnings,
        contains(contains('Semantic doctor checks skipped')),
      );
      expect(
        await runCli([
          'doctor',
          '--root',
          scenario.workspace.path,
        ], workingDirectory: scenario.workspace.path),
        2,
      );
      scenario.workspace.write('kareki-config.yaml', '');
      expect(
        await runDoctor([
          '--root',
          scenario.workspace.path,
        ], workingDirectory: scenario.workspace.path),
        2,
      );
    },
  );

  test(
    'doctor recognizes simple-name directives for qualified method findings',
    () async {
      scenario.source('''
class A { void save() {} }
class B {
  // kareki: ignore=save
  void save() {}
}
''', 'A().save(); B();');
      expect(
        (await DoctorRunner().analyze(scenario.doctorRequest())).findings,
        isEmpty,
      );
    },
  );

  test(
    'doctor CLI rejects removed mode options and incomplete resolution',
    () async {
      scenario.source(
        'void save({int? value}) { print(value); }',
        'save(value: 1);',
      );
      scenario.workspace.write('kareki-config.yaml', '');
      expect(
        await runCli([
          'doctor',
          '--root',
          scenario.workspace.path,
          '--format',
          'json',
        ], workingDirectory: scenario.workspace.path),
        0,
      );
      expect(
        await runDoctor([
          '--root',
          scenario.workspace.path,
          '--analysis-mode',
          'legacy',
        ], workingDirectory: scenario.workspace.path),
        64,
      );
      expect(
        await runCli([
          'doctor',
          '--root',
          scenario.workspace.path,
        ], workingDirectory: scenario.workspace.path),
        0,
      );
      scenario.workspace.write('baseline.json', 'do not change');
      scenario.workspace.applyFixture(
        'runner/resolved_arguments/doctor_cli_rejects_removed_mode_options_and_incomplete',
      );
      expect(
        await runDoctor([
          '--root',
          scenario.workspace.path,
        ], workingDirectory: scenario.workspace.path),
        2,
      );
      expect(
        File(
          p.join(scenario.workspace.path, 'baseline.json'),
        ).readAsStringSync(),
        'do not change',
      );
    },
  );
}
