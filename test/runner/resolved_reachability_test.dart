import 'dart:convert';
import 'dart:io';

import 'package:kareki/kareki.dart';
import 'package:kareki/src/cli/cli.dart';
import 'package:kareki/src/entry_points/entry_point_resolver.dart';
import 'package:kareki/src/reachability/resolved_reachability.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/test_workspace.dart';

void main() {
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

  Iterable<String> unused(RunResult result) => result.findings
      .where((f) => f.ruleId == RuleId.unusedElement)
      .map((f) => f.message);

  setUp(() {
    workspace = TestWorkspace.create('kareki_resolved_runner_');
    workspace.writePubspec(name: 'app');
    configurePackages();
    workspace.copyFixture('runner/reachability/setup', 'bin/main.dart');
    workspace.copyFixture('runner/reachability/setup', 'lib/api.dart');
  });
  tearDown(() => workspace.dispose());

  test('dynamic types do not retain same-named constructors', () async {
    workspace.copyFixture(
      'runner/reachability/dynamic_types_do_not_retain_same_named_constructors',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/reachability/dynamic_types_do_not_retain_same_named_constructors',
      'bin/main.dart',
    );
    final result = await analyze();
    expect(result.analysisWarnings, isEmpty);
    expect(unused(result), contains(contains("'Model.dynamic'")));
    workspace.copyFixture(
      'runner/reachability/dynamic_types_do_not_retain_same_named_constructors',
      'bin/main.dart',
      variant: 'edit_2',
    );
    final used = await analyze();
    expect(used.analysisWarnings, isEmpty);
    expect(unused(used), isEmpty);
  });

  test('deferred loaders preserve exact references and argument usage', () async {
    workspace.copyFixture(
      'runner/reachability/deferred_loaders_preserve_exact_references_and_argument',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/reachability/deferred_loaders_preserve_exact_references_and_argument',
      'lib/other.dart',
    );
    workspace.copyFixture(
      'runner/reachability/deferred_loaders_preserve_exact_references_and_argument',
      'bin/main.dart',
    );
    final result = await KarekiRunner().analyze(request(rules: RuleId.all));
    expect(result.analysisWarnings, isEmpty);
    expect(unused(result).where((m) => m.contains("'used'")), isEmpty);
    expect(unused(result).where((m) => m.contains("'unused'")), hasLength(2));
    expect(unused(result), contains(contains("'loadLibrary'")));
    final optional = result.findings.where(
      (f) => f.ruleId == RuleId.unusedParameterOptional,
    );
    expect(optional, hasLength(1));
    expect(optional.single.filePath, endsWith('/lib/other.dart'));
  });

  test(
    'null assertions retain exact fields and getters without homonym edges',
    () async {
      workspace.copyFixture(
        'runner/reachability/null_assertions_retain_exact_fields_and_getters_without',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/null_assertions_retain_exact_fields_and_getters_without',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(
        unused(result),
        unorderedEquals([
          contains("'Unrelated'"),
          contains("'Unrelated.entity'"),
          contains("'Unrelated.value'"),
        ]),
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'test null assertions and function calls cannot create test-only homonyms',
    () async {
      workspace.copyFixture(
        'runner/reachability/test_null_assertions_and_function_calls_cannot_create',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/test_null_assertions_and_function_calls_cannot_create',
        'bin/main.dart',
      );
      workspace.copyFixture(
        'runner/reachability/test_null_assertions_and_function_calls_cannot_create',
        'test/api_test.dart',
      );
      final result = await analyze();
      expect(result.findings, hasLength(3));
      expect(
        result.findings.every((f) => f.ruleId == RuleId.unusedElement),
        isTrue,
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'typed function call syntax retains receivers and arguments only',
    () async {
      workspace.copyFixture(
        'runner/reachability/typed_function_call_syntax_retains_receivers_and',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/typed_function_call_syntax_retains_receivers_and',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(
        unused(result),
        unorderedEquals([
          contains("'Unrelated'"),
          contains("'Unrelated.call'"),
        ]),
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test('nested example sources have one record set owned by the child', () async {
    workspace.write(
      'pubspec.yaml',
      "name: app\nenvironment:\n  sdk: '>=3.10.0 <4.0.0'\nworkspace: [example]\n",
    );
    workspace.write('example/pubspec.yaml', 'name: sample\n');
    configurePackages({'app': '.', 'sample': 'example'});
    workspace.copyFixture(
      'runner/reachability/nested_example_sources_have_one_record_set_owned_by_the',
      'example/lib/main.dart',
    );
    workspace.copyFixture(
      'runner/reachability/nested_example_sources_have_one_record_set_owned_by_the',
      'example/lib/dead.dart',
    );
    final result = await analyze();
    final exampleFindings = result.findings.where(
      (f) => f.filePath.contains('/example/'),
    );
    expect(exampleFindings, hasLength(1));
    expect(exampleFindings.single.message, contains("'unusedExample'"));
    expect(exampleFindings.single.packageName, 'sample');
    expect(result.filesAnalyzed, 4);
    expect(result.analysisWarnings, isEmpty);

    final parentOnly = await KarekiRunner().analyze(request(packages: {'app'}));
    expect(parentOnly.filesAnalyzed, 2);
    expect(parentOnly.findings.every((f) => f.packageName == 'app'), isTrue);
    final childOnly = await KarekiRunner().analyze(
      request(packages: {'sample'}),
    );
    expect(childOnly.filesAnalyzed, 2);
    expect(childOnly.findings.single.stableId, exampleFindings.single.stableId);

    // Analyzer returns canonical paths even when the checkout is opened via
    // a symlink. Reporting and the graph must still share the same records.
    final aliasWorkspace = TestWorkspace.create('kareki_resolved_alias_');
    try {
      final alias = p.join(aliasWorkspace.path, 'checkout');
      Link(alias).createSync(workspace.path);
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

    workspace.write('kareki.yaml', 'ignore:\n  packages: [sample]\n');
    final ignoredChild = await analyze();
    expect(ignoredChild.filesAnalyzed, 2);
    expect(ignoredChild.findings.every((f) => f.packageName == 'app'), isTrue);
    expect(ignoredChild.analysisWarnings, isEmpty);
  });

  test(
    'an example without a workspace package stays owned by its parent',
    () async {
      workspace.copyFixture(
        'runner/reachability/an_example_without_a_workspace_package_stays_owned_by',
        'example/lib/main.dart',
      );
      workspace.copyFixture(
        'runner/reachability/an_example_without_a_workspace_package_stays_owned_by',
        'example/lib/dead.dart',
      );
      final result = await analyze();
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
      workspace.copyFixture(
        'runner/reachability/record_fields_do_not_retain_unrelated_same_named',
        'bin/main.dart',
      );
      workspace.copyFixture(
        'runner/reachability/record_fields_do_not_retain_unrelated_same_named',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/record_fields_do_not_retain_unrelated_same_named',
        'test/api_test.dart',
      );
      final result = await analyze();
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
      workspace.copyFixture(
        'runner/reachability/record_receivers_callable_arguments_and_extension',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/record_receivers_callable_arguments_and_extension',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(result.findings, isEmpty);
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'analyzer-excluded generated libraries and parts still retain references',
    () async {
      workspace.write(
        'analysis_options.yaml',
        "analyzer:\n  exclude: ['**/*.g.dart']\n",
      );
      workspace.copyFixture(
        'runner/reachability/analyzer_excluded_generated_libraries_and_parts_still',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/analyzer_excluded_generated_libraries_and_parts_still',
        'lib/api.g.dart',
      );
      workspace.copyFixture(
        'runner/reachability/analyzer_excluded_generated_libraries_and_parts_still',
        'lib/client.g.dart',
      );
      workspace.copyFixture(
        'runner/reachability/analyzer_excluded_generated_libraries_and_parts_still',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(unused(result), isEmpty);
      expect(result.analysisWarnings, isEmpty);
      expect(
        await runCli([
          '--root',
          workspace.path,
          '--rule',
          'unused_element',
        ], workingDirectory: workspace.path),
        0,
      );
      workspace.copyFixture(
        'runner/reachability/analyzer_excluded_generated_libraries_and_parts_still',
        'lib/client.g.dart',
        variant: 'edit_2',
      );
      workspace.write('baseline.json', 'keep existing baseline');
      expect(
        await runCli([
          '--root',
          workspace.path,
          '--baseline',
          'baseline.json',
          '--write-baseline',
        ], workingDirectory: workspace.path),
        2,
      );
      expect(
        File(p.join(workspace.path, 'baseline.json')).readAsStringSync(),
        'keep existing baseline',
      );
    },
  );

  test('excluded sources select their nested package config and options', () async {
    workspace.write(
      'analysis_options.yaml',
      "analyzer:\n  exclude: ['**/*.g.dart']\n",
    );
    workspace.write(
      'pubspec.yaml',
      "name: app\nenvironment:\n  sdk: '>=3.10.0 <4.0.0'\nworkspace: [packages/child]\n",
    );
    workspace.write(
      'packages/child/pubspec.yaml',
      "name: child\nenvironment:\n  sdk: '>=3.10.0 <4.0.0'\n",
    );
    workspace.write(
      'packages/child/analysis_options.yaml',
      "analyzer:\n  exclude: ['**/*.g.dart']\n",
    );
    workspace.write(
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
    workspace.copyFixture(
      'runner/reachability/excluded_sources_select_their_nested_package_config_and',
      'packages/child/lib/api.dart',
    );
    workspace.copyFixture(
      'runner/reachability/excluded_sources_select_their_nested_package_config_and',
      'packages/child/lib/client.g.dart',
    );
    final result = await analyze();
    expect(unused(result), isNot(contains(contains("'nestedOnly'"))));
    expect(result.analysisWarnings, isEmpty);
  });

  test('analyzer context failures become incomplete-analysis errors', () async {
    final outside = TestWorkspace.create('kareki_outside_context_');
    try {
      outside.copyFixture(
        'runner/reachability/analyzer_context_failures_become_incomplete_analysis/outside',
        'outside.dart',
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
          packageRoots: {'app': workspace.path},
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
    'dot shorthand constructors and extension types retain called bodies',
    () async {
      workspace.copyFixture(
        'runner/reachability/dot_shorthand_constructors_and_extension_types_retain',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/dot_shorthand_constructors_and_extension_types_retain',
        'bin/main.dart',
      );
      expect(unused(await analyze()), isEmpty);
    },
  );

  test(
    'primary declaring fields and their accessors share exact identities',
    () async {
      configureTestPackages(
        workspace.path,
        languageVersion: testLanguageVersion,
      );
      workspace.copyFixture(
        'runner/reachability/primary_declaring_fields_and_their_accessors_share_exact',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/primary_declaring_fields_and_their_accessors_share_exact',
        'bin/main.dart',
      );
      if (!supportsPrimaryConstructors) {
        await expectLater(analyze(), throwsA(isA<ResolvedAnalysisException>()));
        return;
      }
      final result = await analyze();
      expect(unused(result), isEmpty);
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'constructors, inherited setters and field formals retain dependencies',
    () async {
      workspace.copyFixture(
        'runner/reachability/constructors_inherited_setters_and_field_formals_retain',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/constructors_inherited_setters_and_field_formals_retain',
        'bin/main.dart',
      );
      expect(unused(await analyze()), isEmpty);
    },
  );

  test(
    'operator reads and writes, object patterns and enum constructors resolve',
    () async {
      workspace.copyFixture(
        'runner/reachability/operator_reads_and_writes_object_patterns_and_enum',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/operator_reads_and_writes_object_patterns_and_enum',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(unused(result).toList(), [contains("'dead'")]);
    },
  );

  test('conditional package exports preserve every platform', () async {
    workspace.copyFixture(
      'runner/reachability/conditional_package_exports_preserve_every_platform',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_package_exports_preserve_every_platform',
      'lib/stub.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_package_exports_preserve_every_platform',
      'lib/browser.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_package_exports_preserve_every_platform',
      'bin/main.dart',
    );
    final result = await analyze();
    expect(unused(result), isEmpty);
    expect(result.analysisWarnings, isEmpty);
  });

  test('conditional facades retain every branch body, not unused siblings', () async {
    workspace.copyFixture(
      'runner/reachability/conditional_facades_retain_every_branch_body_not_unused',
      'lib/api.dart',
    );
    // Same public namespace; body-only dependencies can differ by branch.
    workspace.copyFixture(
      'runner/reachability/conditional_facades_retain_every_branch_body_not_unused',
      'lib/stub.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_facades_retain_every_branch_body_not_unused',
      'lib/browser.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_facades_retain_every_branch_body_not_unused',
      'lib/helpers.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_facades_retain_every_branch_body_not_unused',
      'bin/main.dart',
    );
    final result = await analyze();
    expect(result.analysisWarnings, isEmpty);
    expect(unused(result).where((m) => m.contains("'extra'")), hasLength(2));
    expect(
      unused(result).where((m) => m.contains("'unrelated'")),
      hasLength(1),
    );
    expect(unused(result).any((m) => m.contains('Used')), isFalse);
  });

  test(
    'conditional getters retain alternate bodies with identical core types',
    () async {
      workspace.copyFixture(
        'runner/reachability/conditional_getters_retain_alternate_bodies_with',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/conditional_getters_retain_alternate_bodies_with',
        'lib/stub.dart',
      );
      workspace.copyFixture(
        'runner/reachability/conditional_getters_retain_alternate_bodies_with',
        'lib/other.dart',
      );
      workspace.copyFixture(
        'runner/reachability/conditional_getters_retain_alternate_bodies_with',
        'lib/helpers.dart',
      );
      workspace.copyFixture(
        'runner/reachability/conditional_getters_retain_alternate_bodies_with',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(unused(result), isEmpty);
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'unreachable compatible facades are not unconditional production roots',
    () async {
      workspace.copyFixture(
        'runner/reachability/unreachable_compatible_facades_are_not_unconditional',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/unreachable_compatible_facades_are_not_unconditional',
        'lib/stub.dart',
      );
      workspace.copyFixture(
        'runner/reachability/unreachable_compatible_facades_are_not_unconditional',
        'lib/other.dart',
      );
      workspace.copyFixture(
        'runner/reachability/unreachable_compatible_facades_are_not_unconditional',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(unused(result), hasLength(2));
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test('conditional facade homonyms outside a directive are not joined', () async {
    workspace.copyFixture(
      'runner/reachability/conditional_facade_homonyms_outside_a_directive_are_not',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_facade_homonyms_outside_a_directive_are_not',
      'lib/stub.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_facade_homonyms_outside_a_directive_are_not',
      'lib/other.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_facade_homonyms_outside_a_directive_are_not',
      'lib/unrelated.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_facade_homonyms_outside_a_directive_are_not',
      'bin/main.dart',
    );
    final result = await analyze();
    expect(unused(result), hasLength(1));
    expect(result.findings.single.filePath, endsWith('unrelated.dart'));
    expect(result.analysisWarnings, isEmpty);
  });

  for (final alternate in <String>[
    'int platform() => 1;',
    'void get platform {}',
    'dynamic platform() => null;',
    'Never platform() => throw 0;',
    'List<int> platform() => [];',
    'void platform() => _helper(); void _helper({int? value}) {}',
    'void platform({int? value}) {}',
    'void platform<T>() {}',
    'platform() {}',
    'void platform() {} class Extra {}',
    'void platform() {} final extra = 1;',
    "export 'shared.dart'; void platform() {}",
    "part 'piece.dart'; void platform() {}",
    "import 'shared.dart' if (custom.nested) 'shared.dart'; void platform() {}",
  ]) {
    test('unsupported conditional namespace retains warning: $alternate', () async {
      workspace.copyFixture(
        'runner/reachability/unsupported_conditional_namespace_retains_warning',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/unsupported_conditional_namespace_retains_warning',
        'lib/stub.dart',
      );
      workspace.write('lib/other.dart', alternate);
      workspace.copyFixture(
        'runner/reachability/unsupported_conditional_namespace_retains_warning',
        'lib/shared.dart',
      );
      workspace.copyFixture(
        'runner/reachability/unsupported_conditional_namespace_retains_warning',
        'lib/piece.dart',
      );
      workspace.copyFixture(
        'runner/reachability/unsupported_conditional_namespace_retains_warning',
        'bin/main.dart',
      );
      final result = await analyze();
      final warning = result.analysisWarnings.firstWhere(
        (w) => w.contains('Conditional'),
      );
      expect(warning, contains('lib/api.dart:1:1'));
      expect(warning, contains('custom.flavor == true'));
      expect(warning, contains('default -> stub.dart'));
      expect(warning, contains('Workspace targets:'));
      expect(unused(result).any((m) => m.contains("'platform'")), isFalse);
    });
  }

  test('conditional facades compare external return types by declaration identity', () async {
    configurePackages({'app': '.', 'dependency': '.dependency'});
    workspace.copyFixture(
      'runner/reachability/conditional_facades_compare_external_return_types_by',
      '.dependency/lib/shared.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_facades_compare_external_return_types_by',
      '.dependency/lib/different.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_facades_compare_external_return_types_by',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_facades_compare_external_return_types_by',
      'lib/stub.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_facades_compare_external_return_types_by',
      'lib/other.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_facades_compare_external_return_types_by',
      'bin/main.dart',
    );
    final compatible = await analyze();
    expect(unused(compatible), isEmpty);
    expect(compatible.analysisWarnings, isEmpty);
    // The display name stays 'Adapter', but the defining library changes.
    workspace.copyFixture(
      'runner/reachability/conditional_facades_compare_external_return_types_by',
      'lib/other.dart',
      variant: 'edit_2',
    );
    final incompatible = await analyze();
    expect(unused(incompatible), isEmpty);
    expect(incompatible.analysisWarnings, contains(contains('Conditional')));
    workspace.copyFixture(
      'runner/reachability/conditional_facades_compare_external_return_types_by',
      'lib/other.dart',
      variant: 'edit_3',
    );
    expect(
      (await analyze()).analysisWarnings,
      contains(contains('Conditional')),
    );
  });

  test('shared targets keep protection when any directive is unsupported', () async {
    workspace.copyFixture(
      'runner/reachability/shared_targets_keep_protection_when_any_directive_is',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/reachability/shared_targets_keep_protection_when_any_directive_is',
      'lib/unsupported.dart',
    );
    workspace.copyFixture(
      'runner/reachability/shared_targets_keep_protection_when_any_directive_is',
      'lib/stub.dart',
    );
    workspace.copyFixture(
      'runner/reachability/shared_targets_keep_protection_when_any_directive_is',
      'lib/other.dart',
    );
    workspace.copyFixture(
      'runner/reachability/shared_targets_keep_protection_when_any_directive_is',
      'bin/main.dart',
    );
    final result = await analyze();
    expect(unused(result), isEmpty);
    final warning = result.analysisWarnings.single;
    expect(warning, contains('Conditional'));
    expect(warning, contains('lib/unsupported.dart'));
    expect(warning, isNot(contains('lib/api.dart:')));
  });

  test(
    'prefixes and combinators retain all alternative bodies without matching unrelated imports',
    () async {
      workspace.copyFixture(
        'runner/reachability/prefixes_and_combinators_retain_all_alternative_bodies',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/prefixes_and_combinators_retain_all_alternative_bodies',
        'lib/stub.dart',
      );
      workspace.copyFixture(
        'runner/reachability/prefixes_and_combinators_retain_all_alternative_bodies',
        'lib/other.dart',
      );
      workspace.copyFixture(
        'runner/reachability/prefixes_and_combinators_retain_all_alternative_bodies',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(result.analysisWarnings, isEmpty);
      expect(unused(result), hasLength(2));
      expect(unused(result).every((m) => m.contains("'hidden'")), isTrue);
    },
  );

  test(
    'all conditional branches are joined including duplicate conditions and third alternatives',
    () async {
      workspace.copyFixture(
        'runner/reachability/all_conditional_branches_are_joined_including_duplicate',
        'lib/api.dart',
      );
      for (final name in ['one', 'two', 'three']) {
        workspace.write('lib/$name.dart', 'void platform() {}');
      }
      workspace.copyFixture(
        'runner/reachability/all_conditional_branches_are_joined_including_duplicate',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(unused(result), isEmpty);
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test('test-only references keep conditional alternatives test-only', () async {
    workspace.copyFixture(
      'runner/reachability/test_only_references_keep_conditional_alternatives_test',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/reachability/test_only_references_keep_conditional_alternatives_test',
      'lib/stub.dart',
    );
    workspace.copyFixture(
      'runner/reachability/test_only_references_keep_conditional_alternatives_test',
      'lib/other.dart',
    );
    workspace.copyFixture(
      'runner/reachability/test_only_references_keep_conditional_alternatives_test',
      'bin/main.dart',
    );
    workspace.copyFixture(
      'runner/reachability/test_only_references_keep_conditional_alternatives_test',
      'test/usage_test.dart',
    );
    final result = await analyze();
    expect(result.analysisWarnings, isEmpty);
    expect(
      result.findings.where((f) => f.ruleId == RuleId.testOnlyUsed),
      hasLength(2),
    );
    expect(unused(result), isEmpty);
  });

  test(
    'mixed test and production conditional targets keep production protection',
    () async {
      workspace.copyFixture(
        'runner/reachability/mixed_test_and_production_conditional_targets_keep',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/mixed_test_and_production_conditional_targets_keep',
        'lib/test/stub.dart',
      );
      workspace.copyFixture(
        'runner/reachability/mixed_test_and_production_conditional_targets_keep',
        'lib/other.dart',
      );
      workspace.copyFixture(
        'runner/reachability/mixed_test_and_production_conditional_targets_keep',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(result.analysisWarnings, contains(contains('Conditional')));
      expect(
        result.findings.where((f) => f.filePath.endsWith('other.dart')),
        isEmpty,
      );
    },
  );

  test(
    'an invalid unselected branch aborts rather than claiming full coverage',
    () async {
      workspace.copyFixture(
        'runner/reachability/an_invalid_unselected_branch_aborts_rather_than_claiming',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/an_invalid_unselected_branch_aborts_rather_than_claiming',
        'lib/stub.dart',
      );
      workspace.copyFixture(
        'runner/reachability/an_invalid_unselected_branch_aborts_rather_than_claiming',
        'lib/other.dart',
      );
      workspace.copyFixture(
        'runner/reachability/an_invalid_unselected_branch_aborts_rather_than_claiming',
        'bin/main.dart',
      );
      await expectLater(analyze(), throwsA(isA<ResolvedAnalysisException>()));
    },
  );

  test(
    'a stale parsed snapshot is retained with a warning, not reported dead',
    () async {
      final path = p.join(workspace.path, 'lib/api.dart');
      final file = DeclarationCollector().collect(
        path: path,
        packageName: 'app',
        content: 'void previous() {}',
      );
      workspace.copyFixture(
        'runner/reachability/a_stale_parsed_snapshot_is_retained_with_a_warning_not',
        'lib/api.dart',
      );
      final result = await ResolvedReachability.build(
        files: [file],
        generatedPaths: {},
        entryPoints: EntryPointSet(
          entryPointPaths: {},
          keepAliveAnnotations: {},
        ),
        config: KarekiConfig.defaults(),
        packageRoots: {'app': workspace.path},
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
          packageRoots: {'app': workspace.path},
        ),
        throwsA(isA<ResolvedAnalysisException>()),
      );
    },
  );

  test('unreadable source fails without a partial analysis', () async {
    File(p.join(workspace.path, 'lib/api.dart')).writeAsBytesSync([0xff]);
    await expectLater(analyze, throwsA(isA<ResolvedAnalysisException>()));
  });

  test('CLI warnings and removed mode options are explicit', () async {
    workspace.copyFixture(
      'runner/reachability/cli_warnings_and_removed_mode_options_are_explicit',
      'bin/main.dart',
    );
    expect(
      await runCli([
        '--root',
        workspace.path,
        '--rule',
        'unused_element',
      ], workingDirectory: workspace.path),
      0,
    );
    expect(
      await runCli([
        '--root',
        workspace.path,
        '--analysis-mode',
        'resolved',
      ], workingDirectory: workspace.path),
      64,
    );
    workspace.write('kareki-config.yaml', '');

    workspace.write('kareki-config.yaml', 'analysis_mode: invalid\n');
    expect(
      await runCli([
        'doctor',
        '--root',
        workspace.path,
      ], workingDirectory: workspace.path),
      64,
    );
  });

  test('same-file homonyms separate, including bodies of dead members', () async {
    workspace.copyFixture(
      'runner/reachability/same_file_homonyms_separate_including_bodies_of_dead',
      'bin/main.dart',
    );
    final result = await analyze();
    expect(
      unused(result),
      containsAll([contains("'B.save'"), contains("'deadHelper'")]),
    );
    expect(unused(result), isNot(contains(contains("'A.save'"))));
    expect(result.analysisWarnings, isEmpty);
  });

  test(
    'top-level homonyms and local shadows cannot rescue unrelated APIs',
    () async {
      workspace.copyFixture(
        'runner/reachability/top_level_homonyms_and_local_shadows_cannot_rescue',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/top_level_homonyms_and_local_shadows_cannot_rescue',
        'lib/other.dart',
      );
      workspace.copyFixture(
        'runner/reachability/top_level_homonyms_and_local_shadows_cannot_rescue',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(
        result.findings
            .where((f) => f.ruleId == RuleId.unusedElement)
            .single
            .filePath,
        endsWith('other.dart'),
      );
    },
  );

  test('production and test roots do not merge same-name members', () async {
    workspace.copyFixture(
      'runner/reachability/production_and_test_roots_do_not_merge_same_name_members',
      'test/api_test.dart',
    );
    final result = await analyze();
    final testOnly = result.findings
        .where((f) => f.ruleId == RuleId.testOnlyUsed)
        .map((f) => f.message);
    expect(
      testOnly,
      containsAll([contains("'B.save'"), contains("'deadHelper'")]),
    );
    expect(testOnly, isNot(contains(contains("'A.save'"))));
    expect(unused(result), isEmpty);
  });

  test('generated references keep only their resolved targets alive', () async {
    workspace.copyFixture(
      'runner/reachability/generated_references_keep_only_their_resolved_targets',
      'bin/main.dart',
    );
    workspace.copyFixture(
      'runner/reachability/generated_references_keep_only_their_resolved_targets',
      'lib/client.g.dart',
    );
    final result = await analyze();
    expect(unused(result), contains(contains("'B.save'")));
    expect(unused(result), isNot(contains(contains("'A.save'"))));
  });

  test(
    'interface dispatch without annotations keeps implementations and bodies',
    () async {
      workspace.copyFixture(
        'runner/reachability/interface_dispatch_without_annotations_keeps',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/interface_dispatch_without_annotations_keeps',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(
        unused(result),
        containsAll([contains("'B.save'"), contains("'deadHelper'")]),
      );
      expect(unused(result), isNot(contains(contains("'A.save'"))));
      expect(unused(result), isNot(contains(contains("'usedHelper'"))));
    },
  );

  test(
    'mixin-provided implementations and implicit super constructors survive',
    () async {
      workspace.copyFixture(
        'runner/reachability/mixin_provided_implementations_and_implicit_super',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/mixin_provided_implementations_and_implicit_super',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(unused(result), isEmpty);
    },
  );

  test(
    'field initialization and local closures retain their dependencies',
    () async {
      workspace.copyFixture(
        'runner/reachability/field_initialization_and_local_closures_retain_their',
        'lib/api.dart',
      );
      final result = await analyze();
      expect(unused(result), isNot(contains(contains("'initialize'"))));
      expect(unused(result), isNot(contains(contains("'helper'"))));
    },
  );

  test(
    'explicit accessors, compound assignments and generic methods resolve',
    () async {
      workspace.copyFixture(
        'runner/reachability/explicit_accessors_compound_assignments_and_generic',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/explicit_accessors_compound_assignments_and_generic',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(
        unused(result),
        containsAll([contains("'B.value'"), contains("'B.save'")]),
      );
      expect(unused(result).length, 2);
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test('named constructors do not share reachability with their host', () async {
    workspace.copyFixture(
      'runner/reachability/named_constructors_do_not_share_reachability_with_their',
      'lib/api.dart',
    );
    final result = await analyze();
    expect(
      unused(result),
      containsAll([contains("'A.unused'"), contains("'deadHelper'")]),
    );
    expect(result.analysisWarnings, isEmpty);
  });

  test('unreachable reference cycles stay unreachable', () async {
    workspace.copyFixture(
      'runner/reachability/unreachable_reference_cycles_stay_unreachable',
      'lib/api.dart',
    );
    final result = await analyze();
    expect(
      unused(result),
      containsAll([contains("'first'"), contains("'second'")]),
    );
  });

  test(
    'dynamic references preserve candidates and disclose approximation',
    () async {
      workspace.copyFixture(
        'runner/reachability/dynamic_references_preserve_candidates_and_disclose',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(unused(result), isEmpty);
      expect(
        result.analysisWarnings,
        contains(contains('Unresolved reference "save"')),
      );
    },
  );

  test(
    'dynamic evidence groups sites but does not assert candidate dispatch',
    () async {
      workspace.copyFixture(
        'runner/reachability/dynamic_evidence_groups_sites_but_does_not_assert',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/dynamic_evidence_groups_sites_but_does_not_assert',
        'bin/main.dart',
      );
      final result = await analyze();
      final warning = result.analysisWarnings.single;
      expect(warning, contains('Unresolved reference "[]"'));
      expect(warning, contains('lib/api.dart:3:9'));
      expect(warning, contains('lib/api.dart:4:9'));
      expect(warning, contains('receiver type: dynamic'));
      expect('IndexExpressionImpl; context:'.allMatches(warning), hasLength(5));
      expect(warning, contains('Candidate declarations (not proven targets):'));
      expect(warning, contains('lib/api.dart:1 []'));
      expect(warning, isNot(contains('secret-literal-not-for-logs')));
      expect((await analyze()).analysisWarnings, result.analysisWarnings);
    },
  );

  test('SDK JSON closed reads do not retain same-name index operators', () async {
    workspace.copyFixture(
      'runner/reachability/sdk_json_closed_reads_do_not_retain_same_name_index',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/reachability/sdk_json_closed_reads_do_not_retain_same_name_index',
      'bin/main.dart',
    );
    final result = await analyze();
    expect(result.analysisWarnings, isEmpty);
    expect(unused(result), contains(contains("'indexHelper'")));
  });

  test('SDK JSON proof keeps real source and index argument references', () async {
    workspace.copyFixture(
      'runner/reachability/sdk_json_proof_keeps_real_source_and_index_argument',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/reachability/sdk_json_proof_keeps_real_source_and_index_argument',
      'bin/main.dart',
    );
    final result = await analyze();
    expect(result.analysisWarnings, isEmpty);
    expect(unused(result), contains(contains("'indexHelper'")));
    expect(unused(result), isNot(contains(contains("'source'"))));
    expect(unused(result), isNot(contains(contains("'key'"))));
  });

  test('JSON provenance rejects escape and mutation on any alias', () async {
    const cases = [
      "var root = jsonDecode('{}'); print(root['a'] as String);",
      "var root = jsonDecode('{}'); root = Candidate(); print(root['a']);",
      "final root = jsonDecode('{}'); consume(root); print(root['a'] as String);",
      "final root = jsonDecode('{}'); print(root['a'] as String); consume(root);",
      "final root = jsonDecode('{}'); final alias = root; consume(alias); print(root['a'] as String);",
      "final root = jsonDecode('{}'); final child = root['a']; child['b'] = Candidate(); print(root['a']['b']);",
      "final root = jsonDecode('{}'); root['a'] = Candidate(); print(root['a']['b']);",
      "final root = jsonDecode('{}'); root['a'] += 1; print(root['a'] as int);",
      "final root = jsonDecode('{}'); ++root['a']; print(root['a'] as int);",
      "final root = jsonDecode('{}'); root['a']++; print(root['a'] as int);",
      "final root = jsonDecode('{}'); final read = () => root['a'] as String; print(read());",
      "final root = jsonDecode('{}'); print(root['a'] as String); consume((root as Map).values);",
      "final root = jsonDecode('{}'); print(root['a'] as String); (root as Map).clear();",
      "final root = jsonDecode('{}'); consume(root['a']); print(root['b'] as String);",
      "final root = jsonDecode('{}'); saved = root; print(root['a'] as String);",
      "final root = jsonDecode('{}'); print(root['a'] as String); print((root as Candidate)[0]);",
      "final root = jsonDecode('{}'); print([root]); print(root['a'] as String);",
      "final root = jsonDecode('{}'); print(root['a'] as String); return root;",
      "final root = jsonDecode('{}'); root..['a'] = Candidate(); print(root['a'] as String);",
    ];
    for (final body in cases) {
      workspace.write('lib/api.dart', '''
import 'dart:convert';
dynamic saved;
void consume(dynamic value) {}
class Candidate { int operator [](Object key) => indexHelper(); }
int indexHelper() => 1;
dynamic run() { $body }
''');
      workspace.copyFixture(
        'runner/reachability/json_provenance_rejects_escape_and_mutation_on_any_alias',
        'bin/main.dart',
      );
      final result = await analyze();
      expect(
        result.analysisWarnings,
        contains(contains('Unresolved reference "[]"')),
        reason: body,
      );
      expect(
        unused(result),
        isNot(contains(contains("'indexHelper'"))),
        reason: body,
      );
    }
  });

  test(
    'JSON provenance verifies declaration and the exact codec receiver',
    () async {
      const cases = [
        "sdk.jsonDecode('{}', reviver: (k, v) => Candidate())",
        "sdk.json.decode('{}', reviver: (k, v) => Candidate())",
        "sdk.jsonDecode('{}', reviver: null)",
        "sdk.JsonCodec(reviver: (k, v) => Candidate()).decode('{}')",
        "codec.decode('{}')",
        "decoder('{}')",
        "jsonDecode('{}')",
        "json.decode('{}')",
      ];
      for (final expression in cases) {
        workspace.write('lib/api.dart', '''
import 'dart:convert' as sdk;
class Candidate { int operator [](Object key) => indexHelper(); }
int indexHelper() => 1;
dynamic jsonDecode(String value) => Candidate();
class FakeCodec { dynamic decode(String value) => Candidate(); }
final json = FakeCodec();
void run() {
  final codec = sdk.JsonCodec(reviver: (k, v) => Candidate());
  final decoder = sdk.jsonDecode;
  final root = $expression;
  print(root['a'] as int);
}
''');
        workspace.copyFixture(
          'runner/reachability/json_provenance_verifies_declaration_and_the_exact_codec',
          'bin/main.dart',
        );
        final result = await analyze();
        expect(
          result.analysisWarnings,
          contains(contains('Unresolved reference "[]"')),
          reason: expression,
        );
        expect(
          unused(result),
          isNot(contains(contains("'indexHelper'"))),
          reason: expression,
        );
      }
    },
  );

  test(
    'explicit name roots preserve matching declarations intentionally',
    () async {
      workspace.write('kareki-config.yaml', 'entry_points:\n  names: [save]\n');
      final result = await analyze();
      expect(unused(result), isEmpty);
    },
  );

  test(
    'initializer and host fallback share one diagnostic source site',
    () async {
      workspace.copyFixture(
        'runner/reachability/initializer_and_host_fallback_share_one_diagnostic',
        'lib/api.dart',
      );
      workspace.copyFixture(
        'runner/reachability/initializer_and_host_fallback_share_one_diagnostic',
        'bin/main.dart',
      );
      final result = await analyze();
      final warning = result.analysisWarnings.single;
      expect(warning, contains('Unresolved reference "[]"'));
      expect('IndexExpressionImpl; context:'.allMatches(warning), hasLength(1));
      expect(unused(result), isNot(contains(contains("'Candidate.[]'"))));
    },
  );

  test('keep-alive annotations root only the annotated declaration', () async {
    workspace.write(
      'kareki-config.yaml',
      'keep_alive_annotations:\n  custom: [Keep]\n',
    );
    workspace.copyFixture(
      'runner/reachability/keep_alive_annotations_root_only_the_annotated',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/reachability/keep_alive_annotations_root_only_the_annotated',
      'bin/main.dart',
    );
    final result = await analyze();
    expect(unused(result), contains(contains("'B.save'")));
    expect(unused(result), isNot(contains(contains("'A.save'"))));
  });

  test('part and extension members are reachable through their own IDs', () async {
    workspace.copyFixture(
      'runner/reachability/part_and_extension_members_are_reachable_through_their',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/reachability/part_and_extension_members_are_reachable_through_their',
      'lib/part.dart',
    );
    workspace.copyFixture(
      'runner/reachability/part_and_extension_members_are_reachable_through_their',
      'bin/main.dart',
    );
    expect(unused(await analyze()), isEmpty);
  });

  test('conditional alternatives are protected across platforms', () async {
    workspace.copyFixture(
      'runner/reachability/conditional_alternatives_are_protected_across_platforms',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_alternatives_are_protected_across_platforms',
      'lib/stub.dart',
    );
    workspace.copyFixture(
      'runner/reachability/conditional_alternatives_are_protected_across_platforms',
      'lib/browser.dart',
    );
    final result = await analyze();
    expect(unused(result), isEmpty);
    expect(result.analysisWarnings, contains(contains('Conditional')));
  });

  test(
    'package filter limits findings while sibling references still count',
    () async {
      workspace.write(
        'pubspec.yaml',
        "name: app\nenvironment:\n  sdk: '>=3.10.0 <4.0.0'\nworkspace: [packages/core, packages/other]\n",
      );
      for (final name in ['core', 'other']) {
        workspace.write(
          'packages/$name/pubspec.yaml',
          "name: $name\nresolution: workspace\nenvironment:\n  sdk: '>=3.10.0 <4.0.0'\n",
        );
        workspace.write(
          'packages/$name/lib/api.dart',
          'void save() {}\nvoid dead() {}\n',
        );
      }
      workspace.copyFixture(
        'runner/reachability/package_filter_limits_findings_while_sibling_references',
        'bin/main.dart',
      );
      configurePackages({
        'app': '.',
        'core': 'packages/core',
        'other': 'packages/other',
      });
      final result = await KarekiRunner().analyze(
        request(packages: {'core', 'other'}),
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
      workspace.copyFixture(
        'runner/reachability/resolution_errors_are_explicit_and_cannot_overwrite_a',
        'lib/broken.dart',
      );
      expect(analyze, throwsA(isA<ResolvedAnalysisException>()));
      workspace.write('baseline.json', 'preserve this content');
      final code = await runCli([
        '--root',
        workspace.path,
        '--baseline',
        'baseline.json',
        '--write-baseline',
      ], workingDirectory: workspace.path);
      expect(code, 2);
      expect(
        File(p.join(workspace.path, 'baseline.json')).readAsStringSync(),
        'preserve this content',
      );
    },
  );

  test(
    'missing bootstrap fails resolved mode but non-graph rules still run',
    () async {
      File(
        p.join(workspace.path, '.dart_tool', 'package_config.json'),
      ).deleteSync();
      await expectLater(analyze, throwsA(isA<ResolvedAnalysisException>()));
      final result = await KarekiRunner().analyze(
        request(rules: {RuleId.unusedFile}),
      );
      expect(result.packagesAnalyzed, 1);
    },
  );

  test('run and analyze both resolve declaration identities', () async {
    final result = await KarekiRunner().run(request());
    expect(
      result.findings.map((f) => f.stableId),
      (await analyze()).findings.map((f) => f.stableId),
    );
  });

  test('default resolution, suppression and stable baseline IDs', () async {
    workspace.copyFixture(
      'runner/reachability/default_resolution_suppression_and_stable_baseline_ids',
      'lib/unique.dart',
    );
    workspace.write('kareki-config.yaml', '');
    final result = await analyze();
    final shared = result.findings.firstWhere(
      (f) => f.message.contains("'uniqueDead'"),
    );
    expect(shared.stableId, contains('uniqueDead'));
    expect(
      await runCli([
        '--root',
        workspace.path,
      ], workingDirectory: workspace.path),
      1,
    );
    expect(
      await runCli([
        'doctor',
        '--root',
        workspace.path,
      ], workingDirectory: workspace.path),
      0,
    );
    workspace.copyFixture(
      'runner/reachability/default_resolution_suppression_and_stable_baseline_ids',
      'lib/api.dart',
    );
    expect(unused(await analyze()), isNot(contains(contains("'B.save'"))));
    workspace.write('kareki-config.yaml', 'analysis_mode: invalid\n');
    expect(
      await runCli([
        '--root',
        workspace.path,
      ], workingDirectory: workspace.path),
      64,
    );
  });
}
