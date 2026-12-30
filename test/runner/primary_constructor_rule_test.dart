import 'package:kareki/src/config/kareki_config.dart';
import 'package:kareki/src/model/finding.dart';
import 'package:kareki/src/reachability/resolved_reachability.dart';
import 'package:kareki/src/runner.dart';
import 'package:test/test.dart';

import '../support/test_workspace.dart';

void main() {
  late TestWorkspace workspace;

  setUp(() {
    workspace = TestWorkspace.create('kareki_primary_constructor_');
    workspace.write('pubspec.yaml', '''
name: primary_constructor_workspace
publish_to: none
environment:
  sdk: ">=3.10.0 <4.0.0"
workspace:
  - app
''');
    workspace.write('app/pubspec.yaml', '''
name: app
publish_to: none
environment:
  sdk: ">=3.10.0 <4.0.0"
resolution: workspace
''');
  });

  tearDown(() => workspace.dispose());

  test('primary constructors participate in all applicable rules', () async {
    workspace.copyFixture(
      'runner/primary_constructor_rule/primary_constructors_participate_in_all_applicable_rules',
      'app/lib/api.dart',
    );
    workspace.copyFixture(
      'runner/primary_constructor_rule/primary_constructors_participate_in_all_applicable_rules',
      'app/bin/main.dart',
    );

    configureTestPackages(workspace.path, languageVersion: testLanguageVersion);
    final analysis = KarekiRunner().run(
      RunRequest(
        rootPath: workspace.path,
        config: KarekiConfig.load(workspace.path),
      ),
    );
    if (!supportsPrimaryConstructors) {
      await expectLater(analysis, throwsA(isA<ResolvedAnalysisException>()));
      return;
    }
    final result = await analysis;

    expect(
      result.findings.any(
        (finding) =>
            finding.ruleId == RuleId.unusedElement &&
            finding.message.contains("'usedField'"),
      ),
      isFalse,
    );
    expect(
      result.findings.any(
        (finding) =>
            finding.ruleId == RuleId.unusedElement &&
            finding.message.contains("'Point.unusedField'"),
      ),
      isTrue,
      reason: result.analysisWarnings.join('\n'),
    );
    expect(
      result.findings.any(
        (finding) =>
            finding.ruleId == RuleId.unusedParameter &&
            finding.message.contains("'unusedInput'"),
      ),
      isTrue,
    );
    expect(
      result.findings.any(
        (finding) =>
            finding.ruleId == RuleId.unusedParameterOptional &&
            finding.message.contains("'code'"),
      ),
      isFalse,
    );
    expect(
      result.findings.any(
        (finding) =>
            finding.ruleId == RuleId.unusedParameterOptional &&
            finding.message.contains("'unusedCode'"),
      ),
      isTrue,
    );
  });
}
