import 'package:kareki/src/config/kareki_config.dart';
import 'package:kareki/src/model/finding.dart';
import 'package:kareki/src/runner.dart';
import 'package:test/test.dart';

import '../support/test_workspace.dart';

void main() {
  late TestWorkspace workspace;

  setUp(() {
    workspace = TestWorkspace.create('kareki_exclude_parameter_names_');
    workspace.writePubspec();
    workspace.write('kareki-config.yaml', '''
version: 1
exclude:
  parameter_names: [context]
''');
    workspace.applyFixture('runner/exclude_parameter_names/setup');
  });

  tearDown(() => workspace.dispose());

  test('suppresses matching names for both unused parameter rules', () async {
    final config = KarekiConfig.load(workspace.path);
    expect(config.excludeParameterNames, {'context'});

    final runner = KarekiRunner();
    final variants = await runner.analyzeVariants([
      RunRequest(
        rootPath: workspace.path,
        config: config,
        disregardParameterNameExcludes: true,
      ),
      RunRequest(rootPath: workspace.path, config: config),
    ]);
    final rawFindings = variants[0].findings;
    final findings = variants[1].findings;

    expect(
      rawFindings.any(
        (finding) =>
            finding.ruleId == RuleId.unusedParameter &&
            finding.message.contains("'context'"),
      ),
      isTrue,
      reason: '`context` must be detectable before the allowlist is applied',
    );
    expect(
      rawFindings.any(
        (finding) =>
            finding.ruleId == RuleId.unusedParameterOptional &&
            finding.message.contains("'context'"),
      ),
      isTrue,
      reason: '`context` must be detectable before the allowlist is applied',
    );
    expect(
      findings.any(
        (finding) =>
            finding.ruleId == RuleId.unusedParameter &&
            finding.message.contains("'context'"),
      ),
      isFalse,
    );
    expect(
      findings.any(
        (finding) =>
            finding.ruleId == RuleId.unusedParameterOptional &&
            finding.message.contains("'context'"),
      ),
      isFalse,
    );
    expect(
      findings.any(
        (finding) =>
            finding.ruleId == RuleId.unusedParameter &&
            finding.message.contains("'contextValue'"),
      ),
      isTrue,
      reason: 'parameter-name matching must use exact equality',
    );
    expect(
      findings.any(
        (finding) =>
            finding.ruleId == RuleId.unusedParameterOptional &&
            finding.message.contains("'contextValue'"),
      ),
      isTrue,
      reason: 'parameter-name matching must use exact equality',
    );
    expect(
      findings.any(
        (finding) =>
            finding.ruleId == RuleId.unusedParameterOptional &&
            finding.message.contains("'neverPassed'"),
      ),
      isTrue,
      reason: 'non-matching parameter names must still be reported',
    );
  });
}
