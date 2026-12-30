import 'package:kareki/kareki.dart';
import 'package:kareki/src/reachability/analysis_work.dart';
import 'package:test/test.dart';

import '../support/finding_assertions.dart';
import '../support/test_workspace.dart';

void main() {
  late TestWorkspace workspace;
  late KarekiConfig config;
  setUp(() {
    workspace = TestWorkspace.fromFixture('runner/analysis_variants/setup');
    config = KarekiConfig.load(workspace.path);
  });
  tearDown(() => workspace.dispose());

  test('shared resolution preserves each reporting variant', () async {
    final requests = [
      RunRequest(rootPath: workspace.path, config: config),
      RunRequest(
        rootPath: workspace.path,
        config: config,
        enabledRules: {RuleId.unusedParameter, RuleId.unusedParameterOptional},
        disregardParameterNameExcludes: true,
      ),
      RunRequest(
        rootPath: workspace.path,
        config: config,
        disregardFileLevelIgnores: true,
      ),
    ];
    final runner = KarekiRunner();
    final work = <AnalysisWork>[];
    final batch = await observeAnalysisWork(
      () => runner.analyzeVariants(requests),
      work.add,
    );
    expect(work, [
      AnalysisWork.prepareWorkspace,
      AnalysisWork.createAnalysisContexts,
    ]);
    for (var i = 0; i < requests.length; i++) {
      final independent = await runner.analyze(requests[i]);
      expectEquivalentFindings(batch[i], independent, workspace.path);
    }
    expect(batch[0].findings, isEmpty);
    expect(batch[1].findings.single.stableId, contains('|optparam:option'));
    expect(batch[2].findings.single.message, contains("'dead'"));
  });

  test('a later invocation sees source edits and resolution failures', () async {
    final runner = KarekiRunner();
    final request = RunRequest(
      rootPath: workspace.path,
      config: config,
      disregardParameterNameExcludes: true,
    );
    final work = <AnalysisWork>[];
    Future<RunResult> run() =>
        observeAnalysisWork(() => runner.analyze(request), work.add);
    expect((await run()).findings, hasLength(1));
    workspace.applyFixture(
      'runner/analysis_variants/a_later_invocation_sees_source_edits_and_resolution',
    );
    expect((await run()).findings, isEmpty);
    expect(work, [
      AnalysisWork.prepareWorkspace,
      AnalysisWork.createAnalysisContexts,
      AnalysisWork.prepareWorkspace,
      AnalysisWork.createAnalysisContexts,
    ]);
    workspace.applyFixture(
      'runner/analysis_variants/a_later_invocation_sees_source_edits_and_resolution',
      variant: 'step_02',
    );
    await expectLater(
      runner.analyzeVariants([request, request]),
      throwsA(isA<ResolvedAnalysisException>()),
    );
  });

  test('empty batches and graph-free reporting variants', () async {
    final runner = KarekiRunner();
    final work = <AnalysisWork>[];
    expect(
      await observeAnalysisWork(() => runner.analyzeVariants([]), work.add),
      isEmpty,
    );
    expect(work, isEmpty);
    final results = await observeAnalysisWork(
      () => runner.analyzeVariants([
        RunRequest(
          rootPath: workspace.path,
          config: config,
          enabledRules: {RuleId.unusedPubDependency},
        ),
        RunRequest(
          rootPath: workspace.path,
          config: config,
          enabledRules: {RuleId.unusedFile},
        ),
      ]),
      work.add,
    );
    expect(work, [AnalysisWork.prepareWorkspace]);
    expect(results, hasLength(2));
    expect(results.every((r) => r.findings.isEmpty), isTrue);
  });

  test('work observers are isolated across async invocations', () async {
    final first = <AnalysisWork>[];
    final second = <AnalysisWork>[];
    await Future.wait([
      observeAnalysisWork(() async {
        await Future<void>.value();
        recordAnalysisWork(AnalysisWork.prepareWorkspace);
      }, first.add),
      observeAnalysisWork(() async {
        await Future<void>.value();
        recordAnalysisWork(AnalysisWork.createAnalysisContexts);
      }, second.add),
    ]);
    recordAnalysisWork(AnalysisWork.prepareWorkspace);
    expect(first, [AnalysisWork.prepareWorkspace]);
    expect(second, [AnalysisWork.createAnalysisContexts]);
  });

  test('variants cannot mix source scopes or configurations', () async {
    final request = RunRequest(rootPath: workspace.path, config: config);
    for (final other in [
      RunRequest(rootPath: '${workspace.path}/other', config: config),
      RunRequest(
        rootPath: workspace.path,
        config: config,
        sdkPath: '/other/sdk',
      ),
      RunRequest(rootPath: workspace.path, config: KarekiConfig.defaults()),
      RunRequest(
        rootPath: workspace.path,
        config: config,
        includePackages: {'runner_fixture'},
      ),
    ]) {
      await expectLater(
        KarekiRunner().analyzeVariants([request, other]),
        throwsArgumentError,
      );
    }
  });
}
