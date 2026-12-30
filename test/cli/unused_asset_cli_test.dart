import 'dart:convert';
import 'dart:io';

import 'package:kareki/kareki.dart';
import 'package:kareki/src/doctor/doctor_finding.dart';
import 'package:kareki/src/doctor/doctor_runner.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/cli_harness.dart';
import '../support/test_workspace.dart';

void main() {
  late TestWorkspace workspace;
  setUp(() {
    workspace = TestWorkspace.create('kareki_asset_cli_');
    workspace.write('pubspec.yaml', '''
name: runner_fixture
environment:
  sdk: '>=3.10.0 <4.0.0'
flutter:
  assets:
    - assets/
  fonts:
    - family: ExampleFont
      fonts:
        - asset: fonts/example.ttf
''');
    workspace.write('assets/used.png', 'image');
    workspace.write('assets/dead.png', 'image');
    workspace.copyFixture('cli/unused_asset_cli/setup', 'lib/main.dart');
  });
  tearDown(() => workspace.dispose());

  Future<CliResult> run(List<String> args) =>
      runCliInProcess(args, workingDirectory: workspace.path);

  test('CLI accepts the rule and reports JSON pubspec locations', () async {
    final result = await run(['--rule', 'unused_asset', '--format', 'json']);
    expect(result.exitCode, 1, reason: result.stderr);
    final json = jsonDecode(result.stdout) as Map<String, dynamic>;
    final findings = (json['findings'] as List).cast<Map<String, dynamic>>();
    expect(findings, hasLength(2));
    expect(
      findings.every(
        (f) => f['ruleId'] == 'unused_asset' && f['file'] == 'pubspec.yaml',
      ),
      isTrue,
    );
    expect(
      (await run(['--rule', 'unused_asset'])).stdout,
      contains('[unused_asset] pubspec.yaml:'),
    );
    workspace.write('kareki-config.yaml', 'ignore:\n  rules: [unused_asset]\n');
    expect((await run(['--rule', 'unused_asset'])).exitCode, 0);
  });

  test(
    'explicit SDK works for analysis and doctor; invalid SDK fails closed',
    () async {
      final sdk = p.dirname(p.dirname(Platform.resolvedExecutable));
      final relative = p.relative(sdk, from: workspace.path);
      final normal = await run(['--rule', 'unused_asset', '--format', 'json']);
      final explicit = await run([
        '--rule',
        'unused_asset',
        '--format',
        'json',
        '--sdk-path',
        relative,
      ]);
      expect(explicit.exitCode, 1, reason: explicit.stderr);
      expect(jsonDecode(explicit.stdout), jsonDecode(normal.stdout));
      final doctor = await run([
        'doctor',
        '--format',
        'json',
        '--sdk-path',
        sdk,
      ]);
      expect(doctor.exitCode, 0, reason: doctor.stderr);
      expect(
        (jsonDecode(doctor.stdout) as Map<String, dynamic>)['findings'],
        isEmpty,
      );
      final invalid = p.join(workspace.path, 'missing-sdk');
      for (final args in [
        ['--rule', 'unused_asset', '--sdk-path', invalid],
        ['doctor', '--sdk-path', invalid],
      ]) {
        final result = await run(args);
        expect(result.exitCode, 2, reason: result.stderr);
        expect(result.stdout, isEmpty);
        expect(result.stderr, contains('Resolved analysis incomplete'));
      }
    },
  );

  test(
    'baseline suppresses assets and keeps IDs stable after pubspec movement',
    () async {
      final written = await run([
        '--rule',
        'unused_asset',
        '--baseline',
        'baseline.json',
        '--write-baseline',
      ]);
      expect(written.exitCode, 0, reason: written.stderr);
      final pubspec = File(p.join(workspace.path, 'pubspec.yaml'));
      pubspec.writeAsStringSync('\n${pubspec.readAsStringSync()}');
      final suppressed = await run([
        '--rule',
        'unused_asset',
        '--baseline',
        'baseline.json',
      ]);
      expect(suppressed.exitCode, 0);
      expect(suppressed.stderr, contains('2 suppressed by baseline'));
    },
  );

  test('XML color JSON, baseline stability and doctor exclusions', () async {
    final pubspec = File(p.join(workspace.path, 'pubspec.yaml'));
    pubspec.writeAsStringSync('''
${pubspec.readAsStringSync()}
flutter_gen:
  colors:
    inputs: [colors.xml]
''');
    workspace.write(
      'colors.xml',
      '<resources>\n<color name="black">#000000</color>\n</resources>',
    );
    workspace.copyFixture(
      'cli/unused_asset_cli/xml_color_json_baseline_stability_and_doctor_exclusions',
      'lib/gen/colors.gen.dart',
    );
    final result = await run(['--rule', 'unused_asset', '--format', 'json']);
    expect(result.exitCode, 1, reason: result.stderr);
    final json = jsonDecode(result.stdout) as Map<String, dynamic>;
    final color = (json['findings'] as List)
        .cast<Map<String, dynamic>>()
        .singleWhere((f) => f['message'] == "Unused color 'black'.");
    expect(color['file'], 'colors.xml');
    expect(color['line'], 2);
    expect(
      (await run([
        '--rule',
        'unused_asset',
        '--baseline',
        'baseline.json',
        '--write-baseline',
      ])).exitCode,
      0,
    );
    final xml = File(p.join(workspace.path, 'colors.xml'));
    xml.writeAsStringSync('\n${xml.readAsStringSync()}');
    final suppressed = await run([
      '--rule',
      'unused_asset',
      '--baseline',
      'baseline.json',
    ]);
    expect(suppressed.exitCode, 0, reason: suppressed.stderr);
    expect(suppressed.stderr, contains('3 suppressed by baseline'));
    workspace.write('kareki-config.yaml', 'exclude:\n  names: [black]\n');
    final doctor = await DoctorRunner().run(
      DoctorRequest(
        rootPath: workspace.path,
        config: KarekiConfig.load(workspace.path),
      ),
    );
    expect(
      doctor.findings.where(
        (f) =>
            f.kind == DoctorIssueKind.unusedExclude ||
            f.kind == DoctorIssueKind.unusedExcludeName,
      ),
      isEmpty,
    );
    workspace.write('kareki-config.yaml', 'exclude:\n  files: [colors.xml]\n');
    final filesDoctor = await DoctorRunner().run(
      DoctorRequest(
        rootPath: workspace.path,
        config: KarekiConfig.load(workspace.path),
      ),
    );
    expect(
      filesDoctor.findings.where(
        (f) => f.kind == DoctorIssueKind.unusedExclude,
      ),
      isEmpty,
    );
  });

  test('doctor recognizes live asset path and family exclusions', () async {
    workspace.write('kareki-config.yaml', '''
exclude:
  files: [assets/dead.png]
  names: [ExampleFont, ghost]
''');
    final result = await DoctorRunner().run(
      DoctorRequest(
        rootPath: workspace.path,
        config: KarekiConfig.load(workspace.path),
      ),
    );
    expect(
      result.findings.where((f) => f.kind == DoctorIssueKind.unusedExclude),
      isEmpty,
    );
    expect(
      result.findings
          .where((f) => f.kind == DoctorIssueKind.unusedExcludeName)
          .map((f) => f.subject),
      ['ghost'],
    );
    workspace.write(
      'kareki-config.yaml',
      'exclude:\n  names: [assets/dead.png, ExampleFont, ghost]\n',
    );
    final names = await DoctorRunner().run(
      DoctorRequest(
        rootPath: workspace.path,
        config: KarekiConfig.load(workspace.path),
      ),
    );
    expect(
      names.findings
          .where((f) => f.kind == DoctorIssueKind.unusedExcludeName)
          .map((f) => f.subject),
      ['ghost'],
    );
  });

  test('doctor recognizes pubspec exclusions', () async {
    workspace.write(
      'kareki-config.yaml',
      'exclude:\n  files: [pubspec.yaml]\n',
    );
    final result = await DoctorRunner().run(
      DoctorRequest(
        rootPath: workspace.path,
        config: KarekiConfig.load(workspace.path),
      ),
    );
    expect(
      result.findings.where((f) => f.kind == DoctorIssueKind.unusedExclude),
      isEmpty,
    );
  });
}
