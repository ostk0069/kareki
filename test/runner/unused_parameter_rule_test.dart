import 'package:kareki/src/model/finding.dart';
import 'package:test/test.dart';

import '../support/shared_fixture_scans.dart';

void main() {
  final scans = SharedFixtureScans(
    'unused_parameter',
    rules: {
      'default': null,
      'filtered': {RuleId.unusedElement, RuleId.unusedFile},
    },
  );
  group('unused_parameter', () {
    test('flags body-unused parameters and skips exemptions', () async {
      final result = await scans.result('default');
      final messages = result.findings
          .where((finding) => finding.ruleId == RuleId.unusedParameter)
          .map((finding) => finding.message);

      for (final expectedName in [
        "'unusedOne'",
        "'unusedTwo'",
        "'unusedFive'",
      ]) {
        expect(
          messages.any((message) => message.contains(expectedName)),
          isTrue,
          reason: '$expectedName should be flagged',
        );
      }
      for (final exemptName in [
        "'_'",
        "'__'",
        "'key'",
        "'value'",
        "'unusedThree'",
        "'unusedFour'",
        "'width'",
        "'height'",
        "'used'",
        "'a'",
        "'name'",
        "'title'",
        "'raw'",
        "'rects'",
      ]) {
        expect(
          messages.any((message) => message.contains(exemptName)),
          isFalse,
          reason: '$exemptName must not be flagged',
        );
      }
    });

    test('can be disabled by the rule filter', () async {
      final result = await scans.result('filtered');

      expect(
        result.findings.any(
          (finding) => finding.ruleId == RuleId.unusedParameter,
        ),
        isFalse,
      );
    });
  });
}
