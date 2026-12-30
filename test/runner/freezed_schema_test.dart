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
    workspace.copyFixture(
      'runner/freezed_schema/setup',
      'vendor/freezed_annotation/lib/freezed_annotation.dart',
    );
    workspace.copyFixture('runner/freezed_schema/setup', 'lib/model.dart');
    // Keep the real annotation explicitly prefixed in this same-name test.
    workspace.copyFixture('runner/freezed_schema/setup', 'lib/other.dart');
    workspace.copyFixture(
      'runner/freezed_schema/setup',
      'lib/model.freezed.dart',
    );
    workspace.copyFixture('runner/freezed_schema/setup', 'bin/main.dart');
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
      workspace.copyFixture(
        'runner/freezed_schema/json_generation_switches_follow_annotation_identity',
        'vendor/freezed_annotation/lib/freezed_annotation.dart',
      );
      workspace.copyFixture(
        'runner/freezed_schema/json_generation_switches_follow_annotation_identity',
        'lib/json.g.dart',
      );
      workspace.copyFixture(
        'runner/freezed_schema/json_generation_switches_follow_annotation_identity',
        'lib/json.dart',
      );
      workspace.copyFixture(
        'runner/freezed_schema/json_generation_switches_follow_annotation_identity',
        'bin/main.dart',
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
