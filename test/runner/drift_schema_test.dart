import 'package:kareki/src/config/kareki_config.dart';
import 'package:kareki/src/model/finding.dart';
import 'package:kareki/src/runner.dart';
import 'package:test/test.dart';

import '../support/test_workspace.dart';

void main() {
  late TestWorkspace workspace;

  setUp(() {
    workspace = TestWorkspace.create('kareki_drift_');
    workspace.writePubspec();
    // A resolved dependency fixture, not a name-based annotation exemption.
    workspace.write('vendor/drift/pubspec.yaml', 'name: drift\n');
    workspace.copyFixture(
      'runner/drift_schema/setup',
      'vendor/drift/lib/drift.dart',
    );
    workspace.copyFixture('runner/drift_schema/setup', 'lib/schema.dart');
    workspace.copyFixture('runner/drift_schema/setup', 'lib/homonym.dart');
    workspace.copyFixture('runner/drift_schema/setup', 'bin/main.dart');
  });

  tearDown(() => workspace.dispose());

  Future<List<String>> findings() async => (await KarekiRunner().run(
    RunRequest(
      rootPath: workspace.path,
      config: KarekiConfig.load(workspace.path),
      enabledRules: {RuleId.unusedElement, RuleId.testOnlyUsed},
    ),
  )).findings.map((f) => f.message).toList();

  test('keeps resolved columns, not arbitrary getters or homonyms', () async {
    final messages = await findings();
    for (final name in [
      'Messages.message',
      'Messages.lateColumn',
      'BaseMessages.inherited',
      'ExtraColumns.mixed',
      'columnFactory',
    ]) {
      expect(messages, isNot(contains(contains("'$name'"))));
    }
    for (final name in [
      'Messages.unrelated',
      'Messages.staticColumn',
      'UnusedTable',
      'UnusedTable.unusedColumn',
      'Unrelated.message',
    ]) {
      expect(messages, contains(contains("'$name'")));
    }
  });

  test('disabled or replaced drift preset does not retain columns', () async {
    for (final config in [
      'keep_alive_annotations:\n  presets: [meta]\n',
      'custom_presets:\n  drift:\n    keep_alive_annotations: []\n',
    ]) {
      workspace.write('kareki-config.yaml', config);
      expect(await findings(), contains(contains("'Messages.message'")));
    }
  });

  test('generated overrides do not hide the original schema input', () async {
    workspace.copyFixture(
      'runner/drift_schema/generated_overrides_do_not_hide_the_original_schema',
      'lib/schema.g.dart',
    );
    expect(await findings(), isNot(contains(contains("'Messages.message'"))));
  });
}
