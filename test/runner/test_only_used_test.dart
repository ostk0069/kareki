import 'package:kareki/src/model/finding.dart';
import 'package:test/test.dart';

import '../support/shared_fixture_scans.dart';

void main() {
  final scans = SharedFixtureScans(
    'test_only_used',
    rules: {
      'default': null,
      'filtered': {RuleId.unusedElement, RuleId.unusedFile},
    },
  );
  group('test_only_used', () {
    test('flags production symbols referenced only by tests', () async {
      final result = await scans.result('default');

      expect(
        result.findings.any(
          (finding) =>
              finding.ruleId == RuleId.testOnlyUsed &&
              finding.message.contains("'testOnlyFn'"),
        ),
        isTrue,
      );
      expect(
        result.findings.any(
          (finding) =>
              finding.ruleId == RuleId.testOnlyUsed &&
              finding.message.contains("'TestOnlyClass'"),
        ),
        isTrue,
      );
      expect(
        result.findings.any(
          (finding) =>
              finding.ruleId == RuleId.testOnlyUsed &&
              finding.message.contains("'productionFn'"),
        ),
        isFalse,
      );
      expect(
        result.findings.any(
          (finding) =>
              finding.ruleId == RuleId.unusedElement &&
              finding.message.contains("'testOnlyFn'"),
        ),
        isFalse,
      );
    });

    test('does not flag overrides of production-reachable types', () async {
      final result = await scans.result('default');

      expect(
        result.findings.any(
          (finding) =>
              finding.ruleId == RuleId.testOnlyUsed &&
              finding.message.contains("'ProductionHandler.applyTo'"),
        ),
        isFalse,
        reason:
            'Framework virtual dispatch keeps the actual override contract, so '
            'an override on a reachable type must not be a false positive.',
      );
      expect(
        result.findings.any(
          (finding) =>
              finding.ruleId == RuleId.unusedElement &&
              finding.message.contains("'ProductionHandler.applyTo'"),
        ),
        isFalse,
      );
    });

    test('can be disabled by the rule filter', () async {
      final result = await scans.result('filtered');

      expect(
        result.findings.any((finding) => finding.ruleId == RuleId.testOnlyUsed),
        isFalse,
      );
    });
  });
}
