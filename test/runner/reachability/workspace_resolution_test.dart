import 'dart:convert';
import 'dart:io';

import 'package:kareki/kareki.dart';
import 'package:kareki/src/cli/cli.dart';
import 'package:kareki/src/entry_points/entry_point_resolver.dart';
import 'package:kareki/src/reachability/resolved_reachability.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../support/test_workspace.dart';
import 'scenario.dart';

void main() {
  final scenario = ReachabilityScenario();

  test('nested example sources have one record set owned by the child', () async {
    scenario.workspace.write(
      'pubspec.yaml',
      "name: app\nenvironment:\n  sdk: '>=3.10.0 <4.0.0'\nworkspace: [example]\n",
    );
    scenario.workspace.write('example/pubspec.yaml', 'name: sample\n');
    scenario.configurePackages({'app': '.', 'sample': 'example'});
    scenario.workspace.applyFixture(
      'runner/reachability/nested_example_sources_have_one_record_set_owned_by_the',
    );
    final result = await scenario.analyze();
    final exampleFindings = result.findings.where(
      (f) => f.filePath.contains('/example/'),
    );
    expect(exampleFindings, hasLength(1));
    expect(exampleFindings.single.message, contains("'unusedExample'"));
    expect(exampleFindings.single.packageName, 'sample');
    expect(result.filesAnalyzed, 4);
    expect(result.analysisWarnings, isEmpty);

    final parentOnly = await KarekiRunner().analyze(
      scenario.request(packages: {'app'}),
    );
    expect(parentOnly.filesAnalyzed, 2);
    expect(parentOnly.findings.every((f) => f.packageName == 'app'), isTrue);
    final childOnly = await KarekiRunner().analyze(
      scenario.request(packages: {'sample'}),
    );
    expect(childOnly.filesAnalyzed, 2);
    expect(childOnly.findings.single.stableId, exampleFindings.single.stableId);

    // Analyzer returns canonical paths even when the checkout is opened via
    // a symlink. Reporting and the graph must still share the same records.
    final aliasWorkspace = TestWorkspace.create('kareki_resolved_alias_');
    try {
      final alias = p.join(aliasWorkspace.path, 'checkout');
      Link(alias).createSync(scenario.workspace.path);
      final viaAlias = await KarekiRunner().analyze(
        RunRequest(
          rootPath: alias,
          config: KarekiConfig.load(alias),
          enabledRules: {RuleId.unusedElement, RuleId.testOnlyUsed},
        ),
      );
      expect(viaAlias.filesAnalyzed, 4);
      expect(
        viaAlias.findings.map((f) => '${f.packageName}:${f.message}'),
        unorderedEquals(
          result.findings.map((f) => '${f.packageName}:${f.message}'),
        ),
      );
      expect(viaAlias.analysisWarnings, isEmpty);
    } finally {
      aliasWorkspace.dispose();
    }

    scenario.workspace.write('kareki.yaml', 'ignore:\n  packages: [sample]\n');
    final ignoredChild = await scenario.analyze();
    expect(ignoredChild.filesAnalyzed, 2);
    expect(ignoredChild.findings.every((f) => f.packageName == 'app'), isTrue);
    expect(ignoredChild.analysisWarnings, isEmpty);
  });

  test(
    'an example without a workspace package stays owned by its parent',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/an_example_without_a_workspace_package_stays_owned_by',
      );
      final result = await scenario.analyze();
      final exampleFindings = result.findings.where(
        (f) => f.filePath.contains('/example/'),
      );
      expect(exampleFindings, hasLength(1));
      expect(exampleFindings.single.message, contains("'unusedExample'"));
      expect(exampleFindings.single.packageName, 'app');
      expect(result.filesAnalyzed, 4);
    },
  );

  test(
    'record fields do not retain unrelated same-named declarations',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/record_fields_do_not_retain_unrelated_same_named',
      );
      final result = await scenario.analyze();
      // The existing reporting policy excludes dollar-prefixed names; the $1
      // access is still checked for spurious fallback via analysisWarnings.
      expect(result.findings, hasLength(3));
      expect(
        unused(result),
        containsAll([
          contains("'Unused'"),
          contains("'Unused.flag'"),
          contains("'Unused.action'"),
        ]),
      );
      expect(
        result.findings.every((f) => f.ruleId == RuleId.unusedElement),
        isTrue,
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'record receivers, callable arguments and extension members stay live',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/record_receivers_callable_arguments_and_extension',
      );
      final result = await scenario.analyze();
      expect(result.findings, isEmpty);
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'analyzer-excluded generated libraries and parts still retain references',
    () async {
      scenario.workspace.write(
        'analysis_options.yaml',
        "analyzer:\n  exclude: ['**/*.g.dart']\n",
      );
      scenario.workspace.applyFixture(
        'runner/reachability/analyzer_excluded_generated_libraries_and_parts_still',
      );
      final result = await scenario.analyze();
      expect(unused(result), isEmpty);
      expect(result.analysisWarnings, isEmpty);
      expect(
        await runCli([
          '--root',
          scenario.workspace.path,
          '--rule',
          'unused_element',
        ], workingDirectory: scenario.workspace.path),
        0,
      );
      scenario.workspace.applyFixture(
        'runner/reachability/analyzer_excluded_generated_libraries_and_parts_still',
        variant: 'edit_2',
      );
      scenario.workspace.write('baseline.json', 'keep existing baseline');
      expect(
        await runCli([
          '--root',
          scenario.workspace.path,
          '--baseline',
          'baseline.json',
          '--write-baseline',
        ], workingDirectory: scenario.workspace.path),
        2,
      );
      expect(
        File(
          p.join(scenario.workspace.path, 'baseline.json'),
        ).readAsStringSync(),
        'keep existing baseline',
      );
    },
  );

  test('excluded sources select their nested package config and options', () async {
    scenario.workspace.write(
      'analysis_options.yaml',
      "analyzer:\n  exclude: ['**/*.g.dart']\n",
    );
    scenario.workspace.write(
      'pubspec.yaml',
      "name: app\nenvironment:\n  sdk: '>=3.10.0 <4.0.0'\nworkspace: [packages/child]\n",
    );
    scenario.workspace.write(
      'packages/child/pubspec.yaml',
      "name: child\nenvironment:\n  sdk: '>=3.10.0 <4.0.0'\n",
    );
    scenario.workspace.write(
      'packages/child/analysis_options.yaml',
      "analyzer:\n  exclude: ['**/*.g.dart']\n",
    );
    scenario.workspace.write(
      'packages/child/.dart_tool/package_config.json',
      jsonEncode({
        'configVersion': 2,
        'packages': [
          {
            'name': 'child',
            'rootUri': '../',
            'packageUri': 'lib/',
            'languageVersion': '3.10',
          },
        ],
      }),
    );
    scenario.workspace.applyFixture(
      'runner/reachability/excluded_sources_select_their_nested_package_config_and',
    );
    final result = await scenario.analyze();
    expect(unused(result), isNot(contains(contains("'nestedOnly'"))));
    expect(result.analysisWarnings, isEmpty);
  });

  test('analyzer context failures become incomplete-analysis errors', () async {
    final outside = TestWorkspace.create('kareki_outside_context_');
    try {
      outside.applyFixture(
        'runner/reachability/analyzer_context_failures_become_incomplete_analysis/outside',
      );
      final path = p.join(outside.path, 'outside.dart');
      final file = DeclarationCollector().collect(
        path: path,
        packageName: 'app',
        content: 'void outside() {}',
      );
      await expectLater(
        ResolvedReachability.build(
          files: [file],
          generatedPaths: {},
          entryPoints: EntryPointSet(
            entryPointPaths: {},
            keepAliveAnnotations: {},
          ),
          config: KarekiConfig.defaults(),
          packageRoots: {'app': scenario.workspace.path},
        ),
        throwsA(
          isA<ResolvedAnalysisException>().having(
            (e) => e.diagnostics.join(),
            'diagnostics',
            contains('No owning analysis context'),
          ),
        ),
      );
    } finally {
      outside.dispose();
    }
  });

  test(
    'a stale parsed snapshot is retained with a warning, not reported dead',
    () async {
      final path = p.join(scenario.workspace.path, 'lib/api.dart');
      final file = DeclarationCollector().collect(
        path: path,
        packageName: 'app',
        content: 'void previous() {}',
      );
      scenario.workspace.applyFixture(
        'runner/reachability/a_stale_parsed_snapshot_is_retained_with_a_warning_not',
      );
      final result = await ResolvedReachability.build(
        files: [file],
        generatedPaths: {},
        entryPoints: EntryPointSet(
          entryPointPaths: {},
          keepAliveAnnotations: {},
        ),
        config: KarekiConfig.defaults(),
        packageRoots: {'app': scenario.workspace.path},
      );
      expect(result.reachable, contains(file.declarations.single));
      expect(result.warnings, contains(contains('Could not map')));
      File(path).deleteSync();
      await expectLater(
        ResolvedReachability.build(
          files: [file],
          generatedPaths: {},
          entryPoints: EntryPointSet(
            entryPointPaths: {},
            keepAliveAnnotations: {},
          ),
          config: KarekiConfig.defaults(),
          packageRoots: {'app': scenario.workspace.path},
        ),
        throwsA(isA<ResolvedAnalysisException>()),
      );
    },
  );

  test('unreadable source fails without a partial analysis', () async {
    File(
      p.join(scenario.workspace.path, 'lib/api.dart'),
    ).writeAsBytesSync([0xff]);
    await expectLater(
      scenario.analyze,
      throwsA(isA<ResolvedAnalysisException>()),
    );
  });

  test('CLI warnings and removed mode options are explicit', () async {
    scenario.workspace.applyFixture(
      'runner/reachability/cli_warnings_and_removed_mode_options_are_explicit',
    );
    expect(
      await runCli([
        '--root',
        scenario.workspace.path,
        '--rule',
        'unused_element',
      ], workingDirectory: scenario.workspace.path),
      0,
    );
    expect(
      await runCli([
        '--root',
        scenario.workspace.path,
        '--analysis-mode',
        'resolved',
      ], workingDirectory: scenario.workspace.path),
      64,
    );
    scenario.workspace.write('kareki-config.yaml', '');

    scenario.workspace.write('kareki-config.yaml', 'analysis_mode: invalid\n');
    expect(
      await runCli([
        'doctor',
        '--root',
        scenario.workspace.path,
      ], workingDirectory: scenario.workspace.path),
      64,
    );
  });

  test(
    'package filter limits findings while sibling references still count',
    () async {
      scenario.workspace.write(
        'pubspec.yaml',
        "name: app\nenvironment:\n  sdk: '>=3.10.0 <4.0.0'\nworkspace: [packages/core, packages/other]\n",
      );
      for (final name in ['core', 'other']) {
        scenario.workspace.write(
          'packages/$name/pubspec.yaml',
          "name: $name\nresolution: workspace\nenvironment:\n  sdk: '>=3.10.0 <4.0.0'\n",
        );
        scenario.workspace.write(
          'packages/$name/lib/api.dart',
          'void save() {}\nvoid dead() {}\n',
        );
      }
      scenario.workspace.applyFixture(
        'runner/reachability/package_filter_limits_findings_while_sibling_references',
      );
      scenario.configurePackages({
        'app': '.',
        'core': 'packages/core',
        'other': 'packages/other',
      });
      final result = await KarekiRunner().analyze(
        scenario.request(packages: {'core', 'other'}),
      );
      final deadSaves = result.findings.where(
        (f) => f.ruleId == RuleId.unusedElement && f.message.contains("'save'"),
      );
      expect(deadSaves.single.packageName, 'other');
      expect(result.packagesAnalyzed, 2);
      expect(result.findings.every((f) => f.packageName != 'app'), isTrue);
    },
  );

  test(
    'resolution errors are explicit and cannot overwrite a baseline',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/resolution_errors_are_explicit_and_cannot_overwrite_a',
      );
      expect(scenario.analyze, throwsA(isA<ResolvedAnalysisException>()));
      scenario.workspace.write('baseline.json', 'preserve this content');
      final code = await runCli([
        '--root',
        scenario.workspace.path,
        '--baseline',
        'baseline.json',
        '--write-baseline',
      ], workingDirectory: scenario.workspace.path);
      expect(code, 2);
      expect(
        File(
          p.join(scenario.workspace.path, 'baseline.json'),
        ).readAsStringSync(),
        'preserve this content',
      );
    },
  );

  test(
    'missing bootstrap fails resolved mode but non-graph rules still run',
    () async {
      File(
        p.join(scenario.workspace.path, '.dart_tool', 'package_config.json'),
      ).deleteSync();
      await expectLater(
        scenario.analyze,
        throwsA(isA<ResolvedAnalysisException>()),
      );
      final result = await KarekiRunner().analyze(
        scenario.request(rules: {RuleId.unusedFile}),
      );
      expect(result.packagesAnalyzed, 1);
    },
  );
}
