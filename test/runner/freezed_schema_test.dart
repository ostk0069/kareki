import 'package:kareki/kareki.dart';
import 'package:test/test.dart';

import '../support/test_workspace.dart';

void main() {
  late TestWorkspace workspace;
  setUp(() {
    workspace = TestWorkspace.create('kareki_freezed_');
    workspace.writePubspec(name: 'app');
    workspace.write(
      'vendor/freezed_annotation/pubspec.yaml',
      'name: freezed_annotation\n',
    );
    workspace.applyFixture('runner/freezed_schema/setup');
    // Keep the real annotation explicitly prefixed in this same-name test.
    workspace.applyFixture('runner/freezed_schema/setup', variant: 'step_02');
  });
  tearDown(() => workspace.dispose());

  Future<RunResult> analyze() => KarekiRunner().analyze(
    RunRequest(
      rootPath: workspace.path,
      config: KarekiConfig.load(workspace.path),
      enabledRules: {RuleId.unusedElement, RuleId.testOnlyUsed},
    ),
  );

  test(
    'keeps actual Freezed factories without retaining homonyms or bodies',
    () async {
      final result = await analyze();
      expect(result.analysisWarnings, isEmpty);
      final messages = result.findings.map((f) => f.message);
      expect(messages, isNot(contains(contains("'Model.dynamic'"))));
      expect(messages, isNot(contains(contains("'Prefixed.variant'"))));
      expect(messages, contains(contains("'Model.manual'")));
      expect(messages, contains(contains("'Homonym.variant'")));
    },
  );

  test('disabled and replaced presets do not add factory edges', () async {
    for (final config in [
      'keep_alive_annotations:\n  presets: [meta]\n',
      'custom_presets:\n  freezed:\n    keep_alive_annotations: []\n',
    ]) {
      workspace.write('kareki-config.yaml', config);
      expect(
        (await analyze()).findings.map((f) => f.message),
        contains(contains("'Model.dynamic'")),
      );
    }
  });

  test(
    'JSON generation switches follow annotation identity, shape and options',
    () async {
      workspace.applyFixture(
        'runner/freezed_schema/json_generation_switches_follow_annotation_identity',
      );
      final result = await analyze();
      expect(result.analysisWarnings, isEmpty);
      final messages = result.findings.map((f) => f.message);
      for (final name in ['JsonModel', 'Encoder']) {
        expect(messages, isNot(contains(contains("'$name.fromJson'"))));
      }
      for (final name in ['Disabled', 'Explicit', 'Block', 'HomonymJson']) {
        expect(messages, contains(contains("'$name.fromJson'")));
      }
      workspace.write(
        'kareki-config.yaml',
        'keep_alive_annotations:\n  presets: [meta]\n',
      );
      expect(
        (await analyze()).findings.map((f) => f.message),
        contains(contains("'JsonModel.fromJson'")),
      );
    },
  );
}
