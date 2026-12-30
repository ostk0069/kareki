import 'package:kareki/kareki.dart';
import 'package:kareki/src/reachability/analysis_work.dart';
import 'package:test/test.dart';

import 'support/shared_fixture_scans.dart';

void main() {
  final scans = SharedFixtureScans(
    'test_only_used',
    rules: {
      'default': null,
      'filtered': {RuleId.unusedElement, RuleId.unusedFile},
    },
  );

  test('read-only fixture variants share preparation and resolution', () async {
    final work = <AnalysisWork>[];
    final results = await observeAnalysisWork(
      () => Future.wait([
        scans.result('default'),
        scans.result('filtered'),
        scans.result('default'),
      ]),
      work.add,
    );
    expect(work, [
      AnalysisWork.prepareWorkspace,
      AnalysisWork.createAnalysisContexts,
    ]);
    expect(results[0], same(results[2]));
    expect(
      results[0].findings.map((f) => f.ruleId),
      contains(RuleId.testOnlyUsed),
    );
    expect(
      results[1].findings.map((f) => f.ruleId),
      isNot(contains(RuleId.testOnlyUsed)),
    );
    expect(await scans.result('filtered'), same(results[1]));
    expect(work, hasLength(2));
    await expectLater(scans.result('missing'), throwsArgumentError);
  });
}
