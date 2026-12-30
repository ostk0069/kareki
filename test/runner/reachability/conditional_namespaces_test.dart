import 'package:kareki/kareki.dart';
import 'package:test/test.dart';

import 'scenario.dart';

void main() {
  final scenario = ReachabilityScenario();

  test('conditional package exports preserve every platform', () async {
    scenario.workspace.applyFixture(
      'runner/reachability/conditional_package_exports_preserve_every_platform',
    );
    final result = await scenario.analyze();
    expect(unused(result), isEmpty);
    expect(result.analysisWarnings, isEmpty);
  });

  test(
    'conditional facades retain every branch body, not unused siblings',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/conditional_facades_retain_every_branch_body_not_unused',
      );
      // Same public namespace; body-only dependencies can differ by branch.
      scenario.workspace.applyFixture(
        'runner/reachability/conditional_facades_retain_every_branch_body_not_unused',
        variant: 'step_02',
      );
      final result = await scenario.analyze();
      expect(result.analysisWarnings, isEmpty);
      expect(unused(result).where((m) => m.contains("'extra'")), hasLength(2));
      expect(
        unused(result).where((m) => m.contains("'unrelated'")),
        hasLength(1),
      );
      expect(unused(result).any((m) => m.contains('Used')), isFalse);
    },
  );

  test(
    'conditional getters retain alternate bodies with identical core types',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/conditional_getters_retain_alternate_bodies_with',
      );
      final result = await scenario.analyze();
      expect(unused(result), isEmpty);
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'unreachable compatible facades are not unconditional production roots',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/unreachable_compatible_facades_are_not_unconditional',
      );
      final result = await scenario.analyze();
      expect(unused(result), hasLength(2));
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'conditional facade homonyms outside a directive are not joined',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/conditional_facade_homonyms_outside_a_directive_are_not',
      );
      final result = await scenario.analyze();
      expect(unused(result), hasLength(1));
      expect(result.findings.single.filePath, endsWith('unrelated.dart'));
      expect(result.analysisWarnings, isEmpty);
    },
  );

  for (final alternate in <String>[
    'int platform() => 1;',
    'void get platform {}',
    'dynamic platform() => null;',
    'Never platform() => throw 0;',
    'List<int> platform() => [];',
    'void platform() => _helper(); void _helper({int? value}) {}',
    'void platform({int? value}) {}',
    'void platform<T>() {}',
    'platform() {}',
    'void platform() {} class Extra {}',
    'void platform() {} final extra = 1;',
    "export 'shared.dart'; void platform() {}",
    "part 'piece.dart'; void platform() {}",
    "import 'shared.dart' if (custom.nested) 'shared.dart'; void platform() {}",
  ]) {
    test('unsupported conditional namespace retains warning: $alternate', () async {
      scenario.workspace.applyFixture(
        'runner/reachability/unsupported_conditional_namespace_retains_warning',
      );
      scenario.workspace.write('lib/other.dart', alternate);
      scenario.workspace.applyFixture(
        'runner/reachability/unsupported_conditional_namespace_retains_warning',
        variant: 'step_02',
      );
      final result = await scenario.analyze();
      final warning = result.analysisWarnings.firstWhere(
        (w) => w.contains('Conditional'),
      );
      expect(warning, contains('lib/api.dart:1:1'));
      expect(warning, contains('custom.flavor == true'));
      expect(warning, contains('default -> stub.dart'));
      expect(warning, contains('Workspace targets:'));
      expect(unused(result).any((m) => m.contains("'platform'")), isFalse);
    });
  }

  test(
    'conditional facades compare external return types by declaration identity',
    () async {
      scenario.configurePackages({'app': '.', 'dependency': '.dependency'});
      scenario.workspace.applyFixture(
        'runner/reachability/conditional_facades_compare_external_return_types_by',
      );
      final compatible = await scenario.analyze();
      expect(unused(compatible), isEmpty);
      expect(compatible.analysisWarnings, isEmpty);
      // The display name stays 'Adapter', but the defining library changes.
      scenario.workspace.applyFixture(
        'runner/reachability/conditional_facades_compare_external_return_types_by',
        variant: 'edit_2',
      );
      final incompatible = await scenario.analyze();
      expect(unused(incompatible), isEmpty);
      expect(incompatible.analysisWarnings, contains(contains('Conditional')));
      scenario.workspace.applyFixture(
        'runner/reachability/conditional_facades_compare_external_return_types_by',
        variant: 'edit_3',
      );
      expect(
        (await scenario.analyze()).analysisWarnings,
        contains(contains('Conditional')),
      );
    },
  );

  test(
    'shared targets keep protection when any directive is unsupported',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/shared_targets_keep_protection_when_any_directive_is',
      );
      final result = await scenario.analyze();
      expect(unused(result), isEmpty);
      final warning = result.analysisWarnings.single;
      expect(warning, contains('Conditional'));
      expect(warning, contains('lib/unsupported.dart'));
      expect(warning, isNot(contains('lib/api.dart:')));
    },
  );

  test(
    'prefixes and combinators retain all alternative bodies without matching unrelated imports',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/prefixes_and_combinators_retain_all_alternative_bodies',
      );
      final result = await scenario.analyze();
      expect(result.analysisWarnings, isEmpty);
      expect(unused(result), hasLength(2));
      expect(unused(result).every((m) => m.contains("'hidden'")), isTrue);
    },
  );

  test(
    'all conditional branches are joined including duplicate conditions and third alternatives',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/all_conditional_branches_are_joined_including_duplicate',
      );
      for (final name in ['one', 'two', 'three']) {
        scenario.workspace.write('lib/$name.dart', 'void platform() {}');
      }
      scenario.workspace.applyFixture(
        'runner/reachability/all_conditional_branches_are_joined_including_duplicate',
        variant: 'step_02',
      );
      final result = await scenario.analyze();
      expect(unused(result), isEmpty);
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test('test-only references keep conditional alternatives test-only', () async {
    scenario.workspace.applyFixture(
      'runner/reachability/test_only_references_keep_conditional_alternatives_test',
    );
    final result = await scenario.analyze();
    expect(result.analysisWarnings, isEmpty);
    expect(
      result.findings.where((f) => f.ruleId == RuleId.testOnlyUsed),
      hasLength(2),
    );
    expect(unused(result), isEmpty);
  });

  test(
    'mixed test and production conditional targets keep production protection',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/mixed_test_and_production_conditional_targets_keep',
      );
      final result = await scenario.analyze();
      expect(result.analysisWarnings, contains(contains('Conditional')));
      expect(
        result.findings.where((f) => f.filePath.endsWith('other.dart')),
        isEmpty,
      );
    },
  );

  test(
    'an invalid unselected branch aborts rather than claiming full coverage',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/an_invalid_unselected_branch_aborts_rather_than_claiming',
      );
      await expectLater(
        scenario.analyze(),
        throwsA(isA<ResolvedAnalysisException>()),
      );
    },
  );

  test('conditional alternatives are protected across platforms', () async {
    scenario.workspace.applyFixture(
      'runner/reachability/conditional_alternatives_are_protected_across_platforms',
    );
    final result = await scenario.analyze();
    expect(unused(result), isEmpty);
    expect(result.analysisWarnings, contains(contains('Conditional')));
  });
}
