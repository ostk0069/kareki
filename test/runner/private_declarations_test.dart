import 'dart:convert';

import 'package:kareki/kareki.dart';
import 'package:kareki/src/doctor/doctor_runner.dart';
import 'package:test/test.dart';

import '../support/test_workspace.dart';

void main() {
  late TestWorkspace workspace;

  Future<RunResult> analyze({Set<String>? rules}) => KarekiRunner().analyze(
    RunRequest(
      rootPath: workspace.path,
      config: KarekiConfig.load(workspace.path),
      enabledRules: rules ?? {RuleId.unusedElement, RuleId.testOnlyUsed},
    ),
  );

  List<String> unused(RunResult result) => result.findings
      .where((finding) => finding.ruleId == RuleId.unusedElement)
      .map((finding) => finding.message)
      .toList();

  void mainBody(String body) => workspace.write(
    'bin/main.dart',
    "import 'package:app/api.dart';\nvoid main() { $body }\n",
  );

  setUp(() {
    workspace = TestWorkspace.create('kareki_private_');
    workspace.writePubspec(name: 'app');
    workspace.copyFixture('runner/private_declarations/setup', 'lib/api.dart');
    mainBody('run();');
  });
  tearDown(() => workspace.dispose());

  test('reports private top-level declarations and precise locations', () async {
    workspace.copyFixture(
      'runner/private_declarations/reports_private_top_level_declarations_and_precise',
      'lib/api.dart',
    );
    final result = await analyze();
    expect(result.analysisWarnings, isEmpty);
    expect(
      unused(result),
      unorderedEquals([
        "Unused private classDecl '_Class'.",
        "Unused private mixinDecl '_Mixin'.",
        "Unused private enumDecl '_Enum'.",
        "Unused private enum value '_Enum.value'.",
        "Unused private typedefDecl '_Alias'.",
        "Unused private function '_function'.",
        "Unused private topLevelVariable '_variable'.",
        "Unused private getter '_getter'.",
        "Unused private setter '_setter'.",
        "Unused private extensionDecl '_Extension'.",
        "Unused private method '_Extension.twice'.",
        "Unused private extensionDecl '_Wrapper'.",
      ]),
    );
    final finding = result.findings.singleWhere(
      (finding) => finding.message.contains("'_function'"),
    );
    expect(finding.line, 6);
    expect(finding.column, 6);
    expect(finding.length, 9);
    expect(finding.stableId, endsWith('||_function|function'));
    final json =
        jsonDecode(JsonReporter().render([finding])) as Map<String, dynamic>;
    final entry = (json['findings'] as List).single as Map<String, dynamic>;
    expect(entry['ruleId'], 'unused_element');
  });

  test('used private types retain calls but not unrelated members', () async {
    workspace.copyFixture(
      'runner/private_declarations/used_private_types_retain_calls_but_not_unrelated',
      'lib/api.dart',
    );
    final result = await analyze();
    expect(result.analysisWarnings, isEmpty);
    expect(
      unused(result),
      unorderedEquals([
        "Unused private constructor '_Class._dead'.",
        "Unused private method '_Class.dead'.",
        "Unused private field '_Class._field'.",
        "Unused private getter '_Class._getter'.",
        "Unused private setter '_Class._setter'.",
      ]),
    );
  });

  test('private members of a public type are checked independently', () async {
    workspace.copyFixture(
      'runner/private_declarations/private_members_of_a_public_type_are_checked',
      'lib/api.dart',
    );
    expect(
      unused(await analyze()),
      unorderedEquals([
        "Unused private method 'Public._dead'.",
        "Unused private constructor 'Public._dead'.",
      ]),
    );
  });

  test('dead references and private cycles do not retain declarations', () async {
    workspace.copyFixture(
      'runner/private_declarations/dead_references_and_private_cycles_do_not_retain',
      'lib/api.dart',
    );
    expect(
      unused(await analyze()),
      unorderedEquals([
        "Unused public function 'dead'.",
        "Unused private function '_helper'.",
        "Unused private function '_first'.",
        "Unused private function '_second'.",
      ]),
    );
  });

  for (final path in ['bin/main.dart', 'tool/run.dart', 'test/run_test.dart']) {
    test(
      '$path does not root dead private declarations or their bodies',
      () async {
        workspace.write(path, '''
void main() => _used();
void _used() => _Alive().used();
class _Alive {
  void used() {}
  void dead() {}
}
void _dead() => _dependency();
void _dependency() {}
''');
        final messages = unused(await analyze());
        expect(
          messages,
          containsAll([
            "Unused private method '_Alive.dead'.",
            "Unused private function '_dead'.",
            "Unused private function '_dependency'.",
          ]),
        );
        expect(messages.any((message) => message.contains("'_used'")), isFalse);
        expect(
          messages.any((message) => message.contains("'_Alive.used'")),
          isFalse,
        );
      },
    );
  }

  test('parts share private identities but separate libraries do not', () async {
    workspace.copyFixture(
      'runner/private_declarations/parts_share_private_identities_but_separate_libraries_do',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/private_declarations/parts_share_private_identities_but_separate_libraries_do',
      'lib/impl.dart',
    );
    workspace.copyFixture(
      'runner/private_declarations/parts_share_private_identities_but_separate_libraries_do',
      'lib/other.dart',
    );
    final result = await analyze();
    expect(result.analysisWarnings, isEmpty);
    expect(unused(result), ["Unused private function '_helper'."]);
    expect(result.findings.single.filePath, endsWith('/lib/other.dart'));
  });

  test('dynamic private targets are retained only within their library', () async {
    workspace.copyFixture(
      'runner/private_declarations/dynamic_private_targets_are_retained_only_within_their',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/private_declarations/dynamic_private_targets_are_retained_only_within_their',
      'lib/impl.dart',
    );
    workspace.copyFixture(
      'runner/private_declarations/dynamic_private_targets_are_retained_only_within_their',
      'lib/other.dart',
    );
    final result = await analyze();
    expect(
      unused(result),
      unorderedEquals([
        "Unused private classDecl '_Other'.",
        "Unused private method '_Other._method'.",
      ]),
    );
    expect(result.analysisWarnings, hasLength(1));
    expect(result.analysisWarnings.single, contains('impl.dart'));
    expect(result.analysisWarnings.single, isNot(contains('other.dart')));
  });

  test(
    'constructors, accessors, tear-offs and initializers retain dependencies',
    () async {
      workspace.copyFixture(
        'runner/private_declarations/constructors_accessors_tear_offs_and_initializers_retain',
        'lib/api.dart',
      );
      final result = await analyze();
      expect(result.analysisWarnings, isEmpty);
      expect(unused(result), isEmpty);
    },
  );

  test('same-library private overrides and runtime hooks are retained', () async {
    workspace.copyFixture(
      'runner/private_declarations/same_library_private_overrides_and_runtime_hooks_are',
      'lib/api.dart',
    );
    final result = await analyze();
    expect(result.analysisWarnings, isEmpty);
    expect(unused(result), isEmpty);
  });

  test(
    'explicit entry files and generated files retain private declarations',
    () async {
      workspace.write(
        'kareki-config.yaml',
        'entry_points:\n  files: [lib/api.dart]\n',
      );
      workspace.copyFixture(
        'runner/private_declarations/explicit_entry_files_and_generated_files_retain_private',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/private_declarations/explicit_entry_files_and_generated_files_retain_private',
        'bin/main.dart',
      );
      workspace.copyFixture(
        'runner/private_declarations/explicit_entry_files_and_generated_files_retain_private',
        'lib/use.g.dart',
      );
      workspace.copyFixture(
        'runner/private_declarations/explicit_entry_files_and_generated_files_retain_private',
        'lib/shared.dart',
      );
      final result = await analyze();
      expect(result.analysisWarnings, isEmpty);
      expect(unused(result), isEmpty);
    },
  );

  test(
    'keep-alive annotations and explicit names retain private helpers',
    () async {
      workspace.write('kareki-config.yaml', '''
entry_points:
  names: [_named]
keep_alive_annotations:
  custom: [_Keep]
''');
      workspace.copyFixture(
        'runner/private_declarations/keep_alive_annotations_and_explicit_names_retain_private',
        'lib/api.dart',
      );
      expect(unused(await analyze()), isEmpty);
    },
  );

  test(
    'private test-only helpers are alive without public test-only findings',
    () async {
      workspace.copyFixture(
        'runner/private_declarations/private_test_only_helpers_are_alive_without_public_test',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/private_declarations/private_test_only_helpers_are_alive_without_public_test',
        'test/api_test.dart',
      );
      final result = await analyze();
      expect(unused(result), isEmpty);
      expect(
        result.findings.single.message,
        "Public function 'tested' is only referenced from test code.",
      );
    },
  );

  test(
    'suppression, name exclusions, baseline and doctor recognize private findings',
    () async {
      workspace.write('kareki-config.yaml', 'exclude:\n  names: [_excluded]\n');
      workspace.copyFixture(
        'runner/private_declarations/suppression_name_exclusions_baseline_and_doctor',
        'lib/api.dart',
      );
      final result = await analyze();
      expect(unused(result), ["Unused private function '_dead'."]);
      final baseline = Baseline.fromFindings(
        result.findings,
        rootPath: workspace.path,
      );
      expect(
        baseline.contains(result.findings.single, rootPath: workspace.path),
        isTrue,
      );
      workspace.copyFixture(
        'runner/private_declarations/suppression_name_exclusions_baseline_and_doctor',
        'lib/api.dart',
        variant: 'edit_2',
      );
      expect(
        baseline.contains(
          (await analyze()).findings.single,
          rootPath: workspace.path,
        ),
        isTrue,
      );
      final doctor = await DoctorRunner().analyze(
        DoctorRequest(
          rootPath: workspace.path,
          config: KarekiConfig.load(workspace.path),
        ),
      );
      expect(doctor.findings, isEmpty);
      expect((await analyze(rules: {RuleId.testOnlyUsed})).findings, isEmpty);
    },
  );

  test('file-level ignores and rule disabling apply to private findings', () async {
    workspace.copyFixture(
      'runner/private_declarations/file_level_ignores_and_rule_disabling_apply_to_private',
      'lib/api.dart',
    );
    expect(unused(await analyze()), isEmpty);
    workspace.write(
      'kareki-config.yaml',
      'ignore:\n  rules: [unused_element]\n',
    );
    workspace.copyFixture(
      'runner/private_declarations/file_level_ignores_and_rule_disabling_apply_to_private',
      'lib/api.dart',
      variant: 'edit_2',
    );
    expect((await analyze()).findings, isEmpty);
  });

  test(
    'private enum values and language declarations retain exact uses',
    () async {
      workspace.copyFixture(
        'runner/private_declarations/private_enum_values_and_language_declarations_retain',
        'lib/api.dart',
      );
      final result = await analyze();
      expect(result.analysisWarnings, isEmpty);
      expect(unused(result), ["Unused private enum value '_Status.dead'."]);
    },
  );

  test('private primary constructor fields use resolved identities', () async {
    if (!supportsPrimaryConstructors) return;
    workspace.copyFixture(
      'runner/private_declarations/private_primary_constructor_fields_use_resolved',
      'lib/api.dart',
    );
    configureTestPackages(workspace.path, languageVersion: testLanguageVersion);
    final result = await analyze();
    expect(result.analysisWarnings, isEmpty);
    expect(unused(result), ["Unused private field '_Point._dead'."]);
  });

  test(
    'sole private constructors preserve intentional construction barriers',
    () async {
      workspace.copyFixture(
        'runner/private_declarations/sole_private_constructors_preserve_intentional',
        'lib/api.dart',
      );
      final result = await analyze();
      expect(result.analysisWarnings, isEmpty);
      expect(
        unused(result),
        unorderedEquals([
          "Unused public classDecl 'Unused'.",
          "Unused private constructor 'Unused._'.",
          "Unused public field 'Unused.value'.",
          "Unused private constructor 'Multiple._dead'.",
        ]),
      );
    },
  );
}
