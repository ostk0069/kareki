import 'package:kareki/src/model/finding.dart';
import 'package:test/test.dart';

import '../support/shared_fixture_scans.dart';

void main() {
  final scans = SharedFixtureScans(
    'unused_parameter_optional',
    rules: {
      'default': null,
      'filtered': {RuleId.unusedElement, RuleId.unusedFile},
    },
  );
  group('unused_parameter_optional', () {
    test('flags never-passed parameters and skips exemptions', () async {
      final result = await scans.result('default');
      final messages = result.findings
          .where((finding) => finding.ruleId == RuleId.unusedParameterOptional)
          .map((finding) => finding.message);

      for (final expectedName in [
        "'port'",
        "'extra'",
        "'retryCount'",
        "'endpoint'",
        "'unusedTag'",
      ]) {
        expect(
          messages.any((message) => message.contains(expectedName)),
          isTrue,
          reason: '$expectedName should be flagged',
        );
      }
      for (final exemptName in [
        "'_'",
        "'unusedAbstractParam'",
        "'width'",
        "'height'",
        "'host'",
        "'timeout'",
        "'tag'",
        "'url'",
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
          (finding) => finding.ruleId == RuleId.unusedParameterOptional,
        ),
        isFalse,
      );
    });
  });
}
