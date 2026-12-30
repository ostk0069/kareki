import 'package:kareki/kareki.dart';
import 'package:kareki/src/cli/cli.dart';
import 'package:test/test.dart';

import '../../support/test_workspace.dart';
import 'scenario.dart';

void main() {
  final scenario = ReachabilityScenario();

  test('dynamic types do not retain same-named constructors', () async {
    scenario.workspace.applyFixture(
      'runner/reachability/dynamic_types_do_not_retain_same_named_constructors',
    );
    final result = await scenario.analyze();
    expect(result.analysisWarnings, isEmpty);
    expect(unused(result), contains(contains("'Model.dynamic'")));
    scenario.workspace.applyFixture(
      'runner/reachability/dynamic_types_do_not_retain_same_named_constructors',
      variant: 'edit_2',
    );
    final used = await scenario.analyze();
    expect(used.analysisWarnings, isEmpty);
    expect(unused(used), isEmpty);
  });

  test('deferred loaders preserve exact references and argument usage', () async {
    scenario.workspace.applyFixture(
      'runner/reachability/deferred_loaders_preserve_exact_references_and_argument',
    );
    final result = await KarekiRunner().analyze(
      scenario.request(rules: RuleId.all),
    );
    expect(result.analysisWarnings, isEmpty);
    expect(unused(result).where((m) => m.contains("'used'")), isEmpty);
    expect(unused(result).where((m) => m.contains("'unused'")), hasLength(2));
    expect(unused(result), contains(contains("'loadLibrary'")));
    final optional = result.findings.where(
      (f) => f.ruleId == RuleId.unusedParameterOptional,
    );
    expect(optional, hasLength(1));
    expect(optional.single.filePath, endsWith('/lib/other.dart'));
  });

  test(
    'null assertions retain exact fields and getters without homonym edges',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/null_assertions_retain_exact_fields_and_getters_without',
      );
      final result = await scenario.analyze();
      expect(
        unused(result),
        unorderedEquals([
          contains("'Unrelated'"),
          contains("'Unrelated.entity'"),
          contains("'Unrelated.value'"),
        ]),
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'test null assertions and function calls cannot create test-only homonyms',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/test_null_assertions_and_function_calls_cannot_create',
      );
      final result = await scenario.analyze();
      expect(result.findings, hasLength(3));
      expect(
        result.findings.every((f) => f.ruleId == RuleId.unusedElement),
        isTrue,
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'typed function call syntax retains receivers and arguments only',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/typed_function_call_syntax_retains_receivers_and',
      );
      final result = await scenario.analyze();
      expect(
        unused(result),
        unorderedEquals([
          contains("'Unrelated'"),
          contains("'Unrelated.call'"),
        ]),
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'dot shorthand constructors and extension types retain called bodies',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/dot_shorthand_constructors_and_extension_types_retain',
      );
      expect(unused(await scenario.analyze()), isEmpty);
    },
  );

  test(
    'primary declaring fields and their accessors share exact identities',
    () async {
      configureTestPackages(
        scenario.workspace.path,
        languageVersion: testLanguageVersion,
      );
      scenario.workspace.applyFixture(
        'runner/reachability/primary_declaring_fields_and_their_accessors_share_exact',
      );
      if (!supportsPrimaryConstructors) {
        await expectLater(
          scenario.analyze(),
          throwsA(isA<ResolvedAnalysisException>()),
        );
        return;
      }
      final result = await scenario.analyze();
      expect(unused(result), isEmpty);
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'constructors, inherited setters and field formals retain dependencies',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/constructors_inherited_setters_and_field_formals_retain',
      );
      expect(unused(await scenario.analyze()), isEmpty);
    },
  );

  test(
    'operator reads and writes, object patterns and enum constructors resolve',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/operator_reads_and_writes_object_patterns_and_enum',
      );
      final result = await scenario.analyze();
      expect(unused(result).toList(), [contains("'dead'")]);
    },
  );

  test('same-file homonyms separate, including bodies of dead members', () async {
    scenario.workspace.applyFixture(
      'runner/reachability/same_file_homonyms_separate_including_bodies_of_dead',
    );
    final result = await scenario.analyze();
    expect(
      unused(result),
      containsAll([contains("'B.save'"), contains("'deadHelper'")]),
    );
    expect(unused(result), isNot(contains(contains("'A.save'"))));
    expect(result.analysisWarnings, isEmpty);
  });

  test(
    'top-level homonyms and local shadows cannot rescue unrelated APIs',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/top_level_homonyms_and_local_shadows_cannot_rescue',
      );
      final result = await scenario.analyze();
      expect(
        result.findings
            .where((f) => f.ruleId == RuleId.unusedElement)
            .single
            .filePath,
        endsWith('other.dart'),
      );
    },
  );

  test('production and test roots do not merge same-name members', () async {
    scenario.workspace.applyFixture(
      'runner/reachability/production_and_test_roots_do_not_merge_same_name_members',
    );
    final result = await scenario.analyze();
    final testOnly = result.findings
        .where((f) => f.ruleId == RuleId.testOnlyUsed)
        .map((f) => f.message);
    expect(
      testOnly,
      containsAll([contains("'B.save'"), contains("'deadHelper'")]),
    );
    expect(testOnly, isNot(contains(contains("'A.save'"))));
    expect(unused(result), isEmpty);
  });

  test('generated references keep only their resolved targets alive', () async {
    scenario.workspace.applyFixture(
      'runner/reachability/generated_references_keep_only_their_resolved_targets',
    );
    final result = await scenario.analyze();
    expect(unused(result), contains(contains("'B.save'")));
    expect(unused(result), isNot(contains(contains("'A.save'"))));
  });

  test(
    'interface dispatch without annotations keeps implementations and bodies',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/interface_dispatch_without_annotations_keeps',
      );
      final result = await scenario.analyze();
      expect(
        unused(result),
        containsAll([contains("'B.save'"), contains("'deadHelper'")]),
      );
      expect(unused(result), isNot(contains(contains("'A.save'"))));
      expect(unused(result), isNot(contains(contains("'usedHelper'"))));
    },
  );

  test(
    'mixin-provided implementations and implicit super constructors survive',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/mixin_provided_implementations_and_implicit_super',
      );
      final result = await scenario.analyze();
      expect(unused(result), isEmpty);
    },
  );

  test(
    'field initialization and local closures retain their dependencies',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/field_initialization_and_local_closures_retain_their',
      );
      final result = await scenario.analyze();
      expect(unused(result), isNot(contains(contains("'initialize'"))));
      expect(unused(result), isNot(contains(contains("'helper'"))));
    },
  );

  test(
    'explicit accessors, compound assignments and generic methods resolve',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/explicit_accessors_compound_assignments_and_generic',
      );
      final result = await scenario.analyze();
      expect(
        unused(result),
        containsAll([contains("'B.value'"), contains("'B.save'")]),
      );
      expect(unused(result).length, 2);
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test('named constructors do not share reachability with their host', () async {
    scenario.workspace.applyFixture(
      'runner/reachability/named_constructors_do_not_share_reachability_with_their',
    );
    final result = await scenario.analyze();
    expect(
      unused(result),
      containsAll([contains("'A.unused'"), contains("'deadHelper'")]),
    );
    expect(result.analysisWarnings, isEmpty);
  });

  test('unreachable reference cycles stay unreachable', () async {
    scenario.workspace.applyFixture(
      'runner/reachability/unreachable_reference_cycles_stay_unreachable',
    );
    final result = await scenario.analyze();
    expect(
      unused(result),
      containsAll([contains("'first'"), contains("'second'")]),
    );
  });

  test(
    'dynamic references preserve candidates and disclose approximation',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/dynamic_references_preserve_candidates_and_disclose',
      );
      final result = await scenario.analyze();
      expect(unused(result), isEmpty);
      expect(
        result.analysisWarnings,
        contains(contains('Unresolved reference "save"')),
      );
    },
  );

  test(
    'dynamic evidence groups sites but does not assert candidate dispatch',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/dynamic_evidence_groups_sites_but_does_not_assert',
      );
      final result = await scenario.analyze();
      final warning = result.analysisWarnings.single;
      expect(warning, contains('Unresolved reference "[]"'));
      expect(warning, contains('lib/api.dart:3:9'));
      expect(warning, contains('lib/api.dart:4:9'));
      expect(warning, contains('receiver type: dynamic'));
      expect('IndexExpressionImpl; context:'.allMatches(warning), hasLength(5));
      expect(warning, contains('Candidate declarations (not proven targets):'));
      expect(warning, contains('lib/api.dart:1 []'));
      expect(warning, isNot(contains('secret-literal-not-for-logs')));
      expect(
        (await scenario.analyze()).analysisWarnings,
        result.analysisWarnings,
      );
    },
  );

  test(
    'explicit name roots preserve matching declarations intentionally',
    () async {
      scenario.workspace.write(
        'kareki-config.yaml',
        'entry_points:\n  names: [save]\n',
      );
      final result = await scenario.analyze();
      expect(unused(result), isEmpty);
    },
  );

  test(
    'initializer and host fallback share one diagnostic source site',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/initializer_and_host_fallback_share_one_diagnostic',
      );
      final result = await scenario.analyze();
      final warning = result.analysisWarnings.single;
      expect(warning, contains('Unresolved reference "[]"'));
      expect('IndexExpressionImpl; context:'.allMatches(warning), hasLength(1));
      expect(unused(result), isNot(contains(contains("'Candidate.[]'"))));
    },
  );

  test('keep-alive annotations root only the annotated declaration', () async {
    scenario.workspace.write(
      'kareki-config.yaml',
      'keep_alive_annotations:\n  custom: [Keep]\n',
    );
    scenario.workspace.applyFixture(
      'runner/reachability/keep_alive_annotations_root_only_the_annotated',
    );
    final result = await scenario.analyze();
    expect(unused(result), contains(contains("'B.save'")));
    expect(unused(result), isNot(contains(contains("'A.save'"))));
  });

  test(
    'part and extension members are reachable through their own IDs',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/part_and_extension_members_are_reachable_through_their',
      );
      expect(unused(await scenario.analyze()), isEmpty);
    },
  );

  test('run and analyze both resolve declaration identities', () async {
    final result = await KarekiRunner().run(scenario.request());
    expect(
      result.findings.map((f) => f.stableId),
      (await scenario.analyze()).findings.map((f) => f.stableId),
    );
  });

  test('default resolution, suppression and stable baseline IDs', () async {
    scenario.workspace.applyFixture(
      'runner/reachability/default_resolution_suppression_and_stable_baseline_ids',
    );
    scenario.workspace.write('kareki-config.yaml', '');
    final result = await scenario.analyze();
    final shared = result.findings.firstWhere(
      (f) => f.message.contains("'uniqueDead'"),
    );
    expect(shared.stableId, contains('uniqueDead'));
    expect(
      await runCli([
        '--root',
        scenario.workspace.path,
      ], workingDirectory: scenario.workspace.path),
      1,
    );
    expect(
      await runCli([
        'doctor',
        '--root',
        scenario.workspace.path,
      ], workingDirectory: scenario.workspace.path),
      0,
    );
    scenario.workspace.applyFixture(
      'runner/reachability/default_resolution_suppression_and_stable_baseline_ids',
      variant: 'step_02',
    );
    expect(
      unused(await scenario.analyze()),
      isNot(contains(contains("'B.save'"))),
    );
    scenario.workspace.write('kareki-config.yaml', 'analysis_mode: invalid\n');
    expect(
      await runCli([
        '--root',
        scenario.workspace.path,
      ], workingDirectory: scenario.workspace.path),
      64,
    );
  });
}
