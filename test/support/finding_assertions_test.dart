import 'package:kareki/kareki.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'finding_assertions.dart';

void main() {
  final root = p.absolute('test_fixtures');
  const id = 'app|<root>/lib/api.dart||unused|function';
  const message = "Unused public function 'unused'.";
  final actual = Finding(
    ruleId: RuleId.unusedElement,
    severity: Severity.warning,
    message: message,
    packageName: 'app',
    filePath: p.join(root, 'lib', 'api.dart'),
    line: 3,
    column: 6,
    length: 6,
    stableId: id,
  );
  final expected = finding(
    id,
    package: 'app',
    file: 'lib/api.dart',
    line: 3,
    column: 6,
    length: 6,
    message: message,
  );
  RunResult result(List<Finding> findings) => RunResult(
    findings: findings,
    packagesAnalyzed: 1,
    filesAnalyzed: 1,
    elapsed: Duration.zero,
  );

  test('finding match is exact, including multiplicity and location', () {
    expectFindings(result([actual]), root, [expected]);
    expect(
      () => expectFindings(result([actual, actual]), root, [expected]),
      throwsA(isA<TestFailure>()),
    );
    expect(
      () => expectFindings(result([]), root, [expected]),
      throwsA(isA<TestFailure>()),
    );
    expect(
      () => expectFindings(result([actual]), root, [
        finding(
          id,
          package: 'app',
          file: 'lib/api.dart',
          line: 4,
          column: 6,
          length: 6,
          message: message,
        ),
      ]),
      throwsA(isA<TestFailure>()),
    );
  });
}
