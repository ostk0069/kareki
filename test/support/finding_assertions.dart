import 'package:kareki/kareki.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// A complete, comparable finding with only the temporary root normalized.
typedef ExpectedFinding = ({
  String ruleId,
  String packageName,
  String stableId,
  String file,
  int line,
  int column,
  int length,
  Severity severity,
  String message,
});

ExpectedFinding finding(
  String stableId, {
  required String package,
  required String file,
  required int line,
  required int column,
  required int length,
  required String message,
  String ruleId = RuleId.unusedElement,
  Severity severity = Severity.warning,
}) => (
  ruleId: ruleId,
  packageName: package,
  stableId: stableId,
  file: file,
  line: line,
  column: column,
  length: length,
  severity: severity,
  message: message,
);

ExpectedFinding findingView(Finding value, String rootPath) => (
  ruleId: value.ruleId,
  packageName: value.packageName,
  stableId: value.stableId.replaceAll(rootPath, '<root>'),
  file: p.posix.joinAll(p.split(p.relative(value.filePath, from: rootPath))),
  line: value.line,
  column: value.column,
  length: value.length,
  severity: value.severity,
  message: value.message.replaceAll(rootPath, '<root>'),
);

/// An exact multiset match: extra findings, missing findings, and incorrect
/// locations or identities fail, even when their display text is similar.
void expectFindings(
  RunResult result,
  String rootPath,
  Iterable<ExpectedFinding> expected,
) {
  expect(
    result.findings.map((value) => findingView(value, rootPath)),
    unorderedEquals(expected),
  );
}

/// Compare reporting variants without losing file locations or warnings.
void expectEquivalentFindings(
  RunResult actual,
  RunResult expected,
  String rootPath,
) {
  expectFindings(
    actual,
    rootPath,
    expected.findings.map((value) => findingView(value, rootPath)),
  );
  expect(actual.analysisWarnings, expected.analysisWarnings);
  expect(actual.filesAnalyzed, expected.filesAnalyzed);
  expect(actual.packagesAnalyzed, expected.packagesAnalyzed);
}
