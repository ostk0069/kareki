import 'package:kareki/kareki.dart';
import 'package:test/test.dart';

import '../../support/test_workspace.dart';

void main() {
  Future<RunResult> analyzeFixture(
    String name, {
    String? variant,
    Set<String>? packages,
  }) {
    final workspace = TestWorkspace.fromFixture(
      'runner/reachability/abstract_getter/$name',
      variant: variant,
    );
    addTearDown(workspace.dispose);
    return KarekiRunner().analyze(
      RunRequest(
        rootPath: workspace.path,
        config: KarekiConfig.load(workspace.path),
        includePackages: packages,
        enabledRules: {RuleId.unusedElement, RuleId.testOnlyUsed},
      ),
    );
  }

  Iterable<String> unused(RunResult result) => result.findings
      .where((f) => f.ruleId == RuleId.unusedElement)
      .map((f) => f.message);

  test('concrete getter reads retain only their abstract contracts', () async {
    final result = await analyzeFixture('concrete_read');
    expect(
      unused(result),
      containsAll([
        contains("'Contract.unused'"),
        contains("'UnrelatedContract.used'"),
        contains("'deadReader'"),
      ]),
    );
    expect(unused(result), isNot(contains(contains("'Contract.used'"))));
    expect(result.analysisWarnings, isEmpty);

    final filtered = await analyzeFixture('concrete_read', packages: {'core'});
    expect(
      unused(filtered),
      unorderedEquals([
        "Unused public getter 'Contract.unused'.",
        "Unused public getter 'UnrelatedContract.used'.",
      ]),
    );
    expect(filtered.analysisWarnings, isEmpty);
  });

  test(
    'inherited field reads follow the receiver, not other implementers',
    () async {
      final before = await analyzeFixture('inherited_field');
      expect(
        unused(before),
        containsAll([
          contains("'Contract.value'"),
          contains("'OtherContract.value'"),
        ]),
      );
      final after = await analyzeFixture(
        'inherited_field',
        variant: 'adapter_read',
      );
      expect(unused(after), contains(contains("'OtherContract.value'")));
      expect(unused(after), isNot(contains(contains("'Contract.value'"))));
      expect(after.analysisWarnings, isEmpty);
    },
  );

  test(
    'abstract getter contracts survive different resolved read forms',
    () async {
      final result = await analyzeFixture('read_forms');
      expect(unused(result), [contains("'Contract.unused'")]);
      final testOnly = result.findings
          .where((f) => f.ruleId == RuleId.testOnlyUsed)
          .map((f) => f.message);
      expect(testOnly, contains(contains("'Contract.testOnly'")));
      expect(testOnly, isNot(contains(contains("'Contract.direct'"))));
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'getter contracts follow initializer reads and compound assignments',
    () async {
      final result = await analyzeFixture('initializer_and_assignment');
      final unusedGetters = result.findings
          .where(
            (f) =>
                f.ruleId == RuleId.unusedElement &&
                f.message.contains('getter'),
          )
          .map((f) => f.message);
      expect(unusedGetters, contains(contains("'Contract.writeOnly'")));
      expect(
        unusedGetters,
        isNot(contains(contains("'Contract.initialized'"))),
      );
      expect(unusedGetters, isNot(contains(contains("'Contract.compound'"))));
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'reading a concrete override does not retain a concrete ancestor getter',
    () async {
      final result = await analyzeFixture('concrete_override');
      expect(
        unused(result),
        containsAll([contains("'Base.value'"), contains("'Contract.value'")]),
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'super reads and dead this reads do not retain a subclass contract',
    () async {
      final before = await analyzeFixture('super_dispatch');
      expect(
        unused(before),
        containsAll([
          contains("'Contract.value'"),
          contains("'Contract.unused'"),
          contains("'Adapter.readThis'"),
        ]),
      );
      expect(unused(before), isNot(contains(contains("'BaseContract.value'"))));
      final after = await analyzeFixture(
        'super_dispatch',
        variant: 'explicit_this',
      );
      expect(unused(after), contains(contains("'Contract.unused'")));
      expect(unused(after), isNot(contains(contains("'Contract.value'"))));
      expect(after.analysisWarnings, isEmpty);
    },
  );

  test(
    'multiple abstract contracts follow only the resolved receiver type',
    () async {
      final interfaceRead = await analyzeFixture('multiple_interfaces');
      expect(
        unused(interfaceRead),
        containsAll([
          contains("'Right.value'"),
          contains("'Left.unused'"),
          contains("'Right.unused'"),
        ]),
      );
      expect(unused(interfaceRead), isNot(contains(contains("'Left.value'"))));
      final concreteRead = await analyzeFixture(
        'multiple_interfaces',
        variant: 'nullable_concrete',
      );
      expect(
        unused(concreteRead),
        unorderedEquals([
          "Unused public getter 'Left.unused'.",
          "Unused public getter 'Right.unused'.",
        ]),
      );
      expect(concreteRead.analysisWarnings, isEmpty);
    },
  );

  test(
    'generated getter reads retain the contract as production usage',
    () async {
      final result = await analyzeFixture('generated_read');
      expect(unused(result), [contains("'Contract.unused'")]);
      final testOnly = result.findings
          .where((f) => f.ruleId == RuleId.testOnlyUsed)
          .map((f) => f.message);
      expect(testOnly, isNot(contains(contains("'Contract.used'"))));
      expect(result.analysisWarnings, isEmpty);
    },
  );
}
