import 'package:kareki/kareki.dart';
import 'package:test/test.dart';

import '../../support/finding_assertions.dart';
import '../../support/test_workspace.dart';

void main() {
  Future<void> checkFixture(
    String name,
    List<ExpectedFinding> expected, {
    String? variant,
    Set<String>? packages,
  }) async {
    final workspace = TestWorkspace.fromFixture(
      'runner/reachability/abstract_getter/$name',
      variant: variant,
    );
    addTearDown(workspace.dispose);
    final result = await KarekiRunner().analyze(
      RunRequest(
        rootPath: workspace.path,
        config: KarekiConfig.load(workspace.path),
        includePackages: packages,
        enabledRules: {RuleId.unusedElement, RuleId.testOnlyUsed},
      ),
    );
    expectFindings(result, workspace.path, expected);
    expect(result.analysisWarnings, isEmpty);
  }

  test('concrete getter reads retain only their abstract contracts', () async {
    await checkFixture('concrete_read', [
      finding(
        'core|<root>/packages/core/lib/contract.dart|Contract|unused|getter',
        package: 'core',
        file: 'packages/core/lib/contract.dart',
        line: 3,
        column: 14,
        length: 6,
        message: "Unused public getter 'Contract.unused'.",
      ),
      finding(
        'core|<root>/packages/core/lib/contract.dart|UnrelatedContract|used|getter',
        package: 'core',
        file: 'packages/core/lib/contract.dart',
        line: 5,
        column: 47,
        length: 4,
        message: "Unused public getter 'UnrelatedContract.used'.",
      ),
      finding(
        'app|<root>/lib/api.dart||deadReader|function',
        package: 'app',
        file: 'lib/api.dart',
        line: 9,
        column: 6,
        length: 10,
        message: "Unused public function 'deadReader'.",
      ),
    ]);
    await checkFixture(
      'concrete_read',
      [
        finding(
          'core|<root>/packages/core/lib/contract.dart|Contract|unused|getter',
          package: 'core',
          file: 'packages/core/lib/contract.dart',
          line: 3,
          column: 14,
          length: 6,
          message: "Unused public getter 'Contract.unused'.",
        ),
        finding(
          'core|<root>/packages/core/lib/contract.dart|UnrelatedContract|used|getter',
          package: 'core',
          file: 'packages/core/lib/contract.dart',
          line: 5,
          column: 47,
          length: 4,
          message: "Unused public getter 'UnrelatedContract.used'.",
        ),
      ],
      packages: {'core'},
    );
  });

  test(
    'inherited field reads follow the receiver, not other implementers',
    () async {
      await checkFixture('inherited_field', [
        finding(
          'app|<root>/lib/api.dart|Contract|value|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 1,
          column: 38,
          length: 5,
          message: "Unused public getter 'Contract.value'.",
        ),
        finding(
          'app|<root>/lib/api.dart|OtherContract|value|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 2,
          column: 43,
          length: 5,
          message: "Unused public getter 'OtherContract.value'.",
        ),
      ]);
      await checkFixture('inherited_field', [
        finding(
          'app|<root>/lib/api.dart|OtherContract|value|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 2,
          column: 43,
          length: 5,
          message: "Unused public getter 'OtherContract.value'.",
        ),
      ], variant: 'adapter_read');
    },
  );

  test(
    'abstract getter contracts survive different resolved read forms',
    () async {
      await checkFixture('read_forms', [
        finding(
          'app|<root>/lib/api.dart|Contract|testOnly|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 9,
          column: 11,
          length: 8,
          message:
              "Public getter 'Contract.testOnly' is only referenced from test code.",
          ruleId: RuleId.testOnlyUsed,
        ),
        finding(
          'app|<root>/lib/api.dart|Contract|unused|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 10,
          column: 11,
          length: 6,
          message: "Unused public getter 'Contract.unused'.",
        ),
      ]);
    },
  );

  test(
    'getter contracts follow initializer reads and compound assignments',
    () async {
      await checkFixture('initializer_and_assignment', [
        finding(
          'app|<root>/lib/api.dart|Contract|compound|setter',
          package: 'app',
          file: 'lib/api.dart',
          line: 4,
          column: 7,
          length: 8,
          message: "Unused public setter 'Contract.compound'.",
        ),
        finding(
          'app|<root>/lib/api.dart|Contract|writeOnly|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 5,
          column: 11,
          length: 9,
          message: "Unused public getter 'Contract.writeOnly'.",
        ),
        finding(
          'app|<root>/lib/api.dart|Contract|writeOnly|setter',
          package: 'app',
          file: 'lib/api.dart',
          line: 6,
          column: 7,
          length: 9,
          message: "Unused public setter 'Contract.writeOnly'.",
        ),
        finding(
          'app|<root>/lib/api.dart|Holder|stored|field',
          package: 'app',
          file: 'lib/api.dart',
          line: 14,
          column: 13,
          length: 6,
          message: "Unused public field 'Holder.stored'.",
        ),
      ]);
    },
  );

  test(
    'reading a concrete override does not retain a concrete ancestor getter',
    () async {
      await checkFixture('concrete_override', [
        finding(
          'app|<root>/lib/api.dart|Base|value|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 1,
          column: 22,
          length: 5,
          message: "Unused public getter 'Base.value'.",
        ),
        finding(
          'app|<root>/lib/api.dart|Contract|value|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 3,
          column: 35,
          length: 5,
          message: "Unused public getter 'Contract.value'.",
        ),
      ]);
    },
  );

  test(
    'super reads and dead this reads do not retain a subclass contract',
    () async {
      await checkFixture('super_dispatch', [
        finding(
          'app|<root>/lib/api.dart|Contract|value|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 2,
          column: 11,
          length: 5,
          message: "Unused public getter 'Contract.value'.",
        ),
        finding(
          'app|<root>/lib/api.dart|Contract|unused|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 3,
          column: 11,
          length: 6,
          message: "Unused public getter 'Contract.unused'.",
        ),
        finding(
          'app|<root>/lib/api.dart|Adapter|readThis|method',
          package: 'app',
          file: 'lib/api.dart',
          line: 12,
          column: 7,
          length: 8,
          message: "Unused public method 'Adapter.readThis'.",
        ),
      ]);
      await checkFixture('super_dispatch', [
        finding(
          'app|<root>/lib/api.dart|Contract|unused|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 3,
          column: 11,
          length: 6,
          message: "Unused public getter 'Contract.unused'.",
        ),
        finding(
          'app|<root>/lib/api.dart|Adapter|readSuper|method',
          package: 'app',
          file: 'lib/api.dart',
          line: 11,
          column: 7,
          length: 9,
          message: "Unused public method 'Adapter.readSuper'.",
        ),
      ], variant: 'explicit_this');
    },
  );

  test(
    'multiple abstract contracts follow only the resolved receiver type',
    () async {
      await checkFixture('multiple_interfaces', [
        finding(
          'app|<root>/lib/api.dart|Left|unused|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 3,
          column: 11,
          length: 6,
          message: "Unused public getter 'Left.unused'.",
        ),
        finding(
          'app|<root>/lib/api.dart|Right|value|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 6,
          column: 11,
          length: 5,
          message: "Unused public getter 'Right.value'.",
        ),
        finding(
          'app|<root>/lib/api.dart|Right|unused|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 7,
          column: 11,
          length: 6,
          message: "Unused public getter 'Right.unused'.",
        ),
      ]);
      await checkFixture('multiple_interfaces', [
        finding(
          'app|<root>/lib/api.dart|Left|unused|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 3,
          column: 11,
          length: 6,
          message: "Unused public getter 'Left.unused'.",
        ),
        finding(
          'app|<root>/lib/api.dart|Right|unused|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 7,
          column: 11,
          length: 6,
          message: "Unused public getter 'Right.unused'.",
        ),
      ], variant: 'nullable_concrete');
    },
  );

  test(
    'generated getter reads retain the contract as production usage',
    () async {
      await checkFixture('generated_read', [
        finding(
          'app|<root>/lib/api.dart|Contract|unused|getter',
          package: 'app',
          file: 'lib/api.dart',
          line: 3,
          column: 11,
          length: 6,
          message: "Unused public getter 'Contract.unused'.",
        ),
      ]);
    },
  );
}
