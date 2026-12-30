import 'package:kareki/src/config/kareki_config.dart';
import 'package:kareki/src/doctor/doctor_runner.dart';
import 'package:kareki/src/model/finding.dart';
import 'package:kareki/src/runner.dart';
import 'package:test/test.dart';

import '../support/test_workspace.dart';

void main() {
  test(
    'reports only internal functions with local and direct test use',
    () async {
      final workspace = TestWorkspace.create('kareki_test_only_public_');
      addTearDown(workspace.dispose);
      workspace.writePubspec(devDependencies: {'meta'});
      workspace.applyFixture(
        'runner/test_only_public/reports_only_internal_functions_with_local_and_direct',
      );

      final config = KarekiConfig.load(workspace.path);
      final results = await KarekiRunner().analyzeVariants([
        RunRequest(rootPath: workspace.path, config: config),
        RunRequest(
          rootPath: workspace.path,
          config: config,
          enabledRules: {RuleId.testOnlyPublic},
        ),
      ]);

      expect(
        results.first.findings.map((finding) => finding.ruleId),
        isNot(contains(RuleId.testOnlyPublic)),
      );
      expect(
        results.last.findings.map((finding) => finding.message),
        unorderedEquals([contains("'sorted'"), contains("'fromPart'")]),
      );
      expect(
        results.last.findings
            .singleWhere((finding) => finding.message.contains("'fromPart'"))
            .filePath,
        endsWith('lib/src/helpers_part.dart'),
      );

      final doctor = await DoctorRunner().run(
        DoctorRequest(rootPath: workspace.path, config: config),
      );
      expect(doctor.analysisWarnings, isEmpty);
      expect(doctor.findings, isEmpty);
    },
  );

  test(
    'protects public API in alternate conditional export namespaces',
    () async {
      final workspace = TestWorkspace.create('kareki_test_only_public_export_');
      addTearDown(workspace.dispose);
      workspace.writePubspec();
      workspace.applyFixture(
        'runner/test_only_public/protects_public_api_in_alternate_conditional_export',
      );

      final result = await KarekiRunner().run(
        RunRequest(
          rootPath: workspace.path,
          config: KarekiConfig.load(workspace.path),
          enabledRules: {RuleId.testOnlyPublic},
        ),
      );
      expect(result.findings, isEmpty);
    },
  );
}
