import 'dart:convert';

import 'package:kareki/kareki.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../support/test_workspace.dart';

/// Each case resolves a separate workspace; no analysis state crosses cases.
class ReachabilityScenario {
  ReachabilityScenario() {
    setUp(() {
      workspace = TestWorkspace.fromFixture('runner/reachability/setup');
      configurePackages();
    });
    tearDown(() => workspace.dispose());
  }

  late TestWorkspace workspace;

  void configurePackages([Map<String, String> packages = const {'app': '.'}]) {
    workspace.write(
      '.dart_tool/package_config.json',
      jsonEncode({
        'configVersion': 2,
        'packages': [
          for (final entry in packages.entries)
            {
              'name': entry.key,
              'rootUri': Uri.directory(
                p.join(workspace.path, entry.value),
              ).toString(),
              'packageUri': 'lib/',
              'languageVersion': '3.10',
            },
        ],
      }),
    );
  }

  RunRequest request({Set<String>? packages, Set<String>? rules}) => RunRequest(
    rootPath: workspace.path,
    config: KarekiConfig.load(workspace.path),
    includePackages: packages,
    enabledRules: rules ?? {RuleId.unusedElement, RuleId.testOnlyUsed},
  );

  Future<RunResult> analyze() => KarekiRunner().analyze(request());
}

Iterable<String> unused(RunResult result) => result.findings
    .where((f) => f.ruleId == RuleId.unusedElement)
    .map((f) => f.message);
