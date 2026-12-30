import 'dart:io';

import 'package:kareki/kareki.dart';
import 'package:kareki/src/entry_points/entry_point_resolver.dart';
import 'package:kareki/src/l10n/flutter_l10n.dart';
import 'package:kareki/src/reachability/resolved_reachability.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/l10n_workspace.dart';
import '../support/test_workspace.dart';

void main() {
  late TestWorkspace workspace;
  setUp(() => workspace = TestWorkspace.create('kareki_l10n_'));
  tearDown(() => workspace.dispose());

  Future<RunResult> analyze({Set<String>? packages, Set<String>? rules}) =>
      KarekiRunner().run(
        RunRequest(
          rootPath: workspace.path,
          config: KarekiConfig.load(workspace.path),
          includePackages: packages,
          enabledRules: rules ?? {RuleId.unusedL10n},
        ),
      );

  Set<String> keys(RunResult result) => result.findings
      .where((f) => f.ruleId == RuleId.unusedL10n)
      .map((f) => f.stableId.split('|l10n:').last)
      .toSet();

  test(
    'getter references ignore generated roots, overrides and unrelated names',
    () async {
      writeL10n(workspace);
      workspace.copyFixture(
        'runner/unused_l10n/getter_references_ignore_generated_roots_overrides_and',
        'lib/main.dart',
      );
      final result = await analyze();
      expect(keys(result), {'dead'});
      expect(
        result.findings.single.filePath,
        p.join(workspace.path, 'lib/l10n/app_en.arb'),
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  for (final use in [
    'void main() {}',
    'void main() { print(AppLocalizations.delegate); print(AppLocalizations.supportedLocales); }',
    'void main() { final value = AppLocalizations.of(Object()); print(value.runtimeType); }',
  ]) {
    test('import and infrastructure do not use keys: $use', () async {
      writeL10n(workspace);
      workspace.write(
        'lib/main.dart',
        "import 'l10n/app_localizations.dart';\n$use",
      );
      expect(keys(await analyze()), {'used', 'dead'});
    });
  }

  test('methods, named arguments, plural/select and tear-offs', () async {
    writeL10n(
      workspace,
      messages: {
        'hello': 'Hello {name}',
        'plural': '{n, plural, other{Items}}',
        'select': '{g, select, other{They}}',
        'dead': 'Dead',
      },
      methods: {
        'hello': 'String name',
        'plural': '{required int n}',
        'select': 'String g',
      },
    );
    workspace.copyFixture(
      'runner/unused_l10n/methods_named_arguments_plural_select_and_tear_offs',
      'lib/main.dart',
    );
    expect(keys(await analyze()), {'dead'});
  });

  test('wrappers, extensions, fields, arguments, aliases and exports', () async {
    writeL10n(workspace);
    workspace.copyFixture(
      'runner/unused_l10n/wrappers_extensions_fields_arguments_aliases_and_exports',
      'lib/facade.dart',
    );
    workspace.copyFixture(
      'runner/unused_l10n/wrappers_extensions_fields_arguments_aliases_and_exports',
      'lib/main.dart',
    );
    final result = await analyze();
    expect(keys(result), {'dead'});
    expect(result.analysisWarnings, isEmpty);
  });

  for (final path in [
    'test/use_test.dart',
    'integration_test/use_test.dart',
    'lib/unreachable.dart',
    'lib/code.g.dart',
  ]) {
    test(
      'reference source $path retains a key regardless of reachability',
      () async {
        writeL10n(workspace);
        workspace.write(path, '''
import 'package:runner_fixture/l10n/app_localizations.dart';
void neverCalled() { print(AppLocalizations.of(Object()).used); }
''');
        expect(keys(await analyze()), {'dead'});
      },
    );
  }

  test('direct locale implementation use maps back to the template', () async {
    writeL10n(workspace);
    workspace.copyFixture(
      'runner/unused_l10n/direct_locale_implementation_use_maps_back_to_the',
      'lib/main.dart',
    );
    expect(keys(await analyze()), {'dead'});
  });

  test(
    'WINTICKET configuration and multiple locales report one template finding',
    () async {
      writeL10n(
        workspace,
        className: 'L10n',
        template: 'intl_messages_ja.arb',
        outputFile: 'l10n.dart',
      );
      workspace.write(
        'lib/l10n/intl_messages_en.arb',
        '{"@@locale":"en","used":"Used","dead":"Dead","extra":"Unused locale-only"}',
      );
      workspace.copyFixture(
        'runner/unused_l10n/winticket_configuration_and_multiple_locales_report_one',
        'lib/main.dart',
      );
      final result = await analyze();
      expect(keys(result), {'dead'});
      expect(result.findings, hasLength(1));
      expect(result.findings.single.filePath, endsWith('intl_messages_ja.arb'));
    },
  );

  test('custom paths, multi-dot output and implicit defaults', () async {
    writeL10n(
      workspace,
      arbDir: 'translations',
      outputDir: 'lib/generated',
      outputFile: 'strings.custom.dart',
      className: 'Strings',
      template: 'main_en.arb',
    );
    workspace.copyFixture(
      'runner/unused_l10n/custom_paths_multi_dot_output_and_implicit_defaults',
      'lib/main.dart',
    );
    expect(keys(await analyze()), {'dead'});
    workspace.dispose();
    workspace = TestWorkspace.create('kareki_l10n_default_');
    writeL10n(workspace, configure: false);
    expect(keys(await analyze()), {'used', 'dead'});
  });

  test(
    'configured outputs outside ordinary source directories are resolved',
    () async {
      writeL10n(workspace, outputDir: 'generated/translations');
      workspace.copyFixture(
        'runner/unused_l10n/configured_outputs_outside_ordinary_source_directories',
        'tool/main.dart',
      );
      expect(keys(await analyze()), {'dead'});
      workspace.copyFixture(
        'runner/unused_l10n/configured_outputs_outside_ordinary_source_directories',
        'tool/main.dart',
        variant: 'edit_2',
      );
      expect(keys(await analyze()), {'used', 'dead'});
    },
  );

  test('cross-package references and same-named resource families', () async {
    workspace.writePubspec(name: 'root');
    workspace.write('melos.yaml', 'name: fixture\npackages: [packages/*]\n');
    writeL10n(workspace, prefix: 'packages/a', packageName: 'a');
    writeL10n(workspace, prefix: 'packages/b', packageName: 'b');
    workspace.copyFixture(
      'runner/unused_l10n/cross_package_references_and_same_named_resource',
      'packages/b/lib/main.dart',
    );
    final result = await analyze();
    expect(
      result.findings
          .map((f) => (f.packageName, f.stableId.split('|l10n:').last))
          .toSet(),
      {('a', 'dead'), ('b', 'used')},
    );
    final scoped = await analyze(packages: {'a'});
    expect(scoped.findings, hasLength(1));
    expect(keys(scoped), {'dead'});
  });

  test('dynamic access retains matching keys and emits a warning', () async {
    writeL10n(workspace);
    workspace.copyFixture(
      'runner/unused_l10n/dynamic_access_retains_matching_keys_and_emits_a_warning',
      'lib/main.dart',
    );
    final result = await analyze();
    expect(keys(result), {'dead'});
    expect(result.analysisWarnings, contains(contains('Localization use')));
  });

  test(
    'external consumers conservatively retain escaping translation families',
    () async {
      writeL10n(workspace);
      workspace.copyFixture(
        'runner/unused_l10n/external_consumers_conservatively_retain_escaping',
        'lib/main.dart',
      );
      final result = await analyze();
      expect(keys(result), isEmpty);
      expect(result.analysisWarnings, contains(contains('unknown consumer')));
    },
  );

  test('object-pattern getters and generic bounds retain exact keys', () async {
    writeL10n(workspace);
    workspace.copyFixture(
      'runner/unused_l10n/object_pattern_getters_and_generic_bounds_retain_exact',
      'lib/main.dart',
    );
    final result = await analyze();
    expect(keys(result), {'dead'});
    expect(result.analysisWarnings, isEmpty);
  });

  test('unproven function values and abstract consumers retain keys', () async {
    writeL10n(workspace);
    workspace.copyFixture(
      'runner/unused_l10n/unproven_function_values_and_abstract_consumers_retain',
      'lib/main.dart',
    );
    final result = await analyze();
    expect(keys(result), isEmpty);
    expect(result.analysisWarnings, contains(contains('unknown consumer')));
  });

  test('escaping one resource family does not hide another family', () async {
    workspace.writePubspec(name: 'root');
    workspace.write('melos.yaml', 'name: fixture\npackages: [packages/*]\n');
    writeL10n(workspace, prefix: 'packages/a', packageName: 'a');
    writeL10n(workspace, prefix: 'packages/b', packageName: 'b');
    workspace.copyFixture(
      'runner/unused_l10n/escaping_one_resource_family_does_not_hide_another',
      'packages/a/lib/main.dart',
    );
    final result = await analyze();
    expect(result.findings.map((f) => f.packageName).toSet(), {'b'});
    expect(keys(result), {'used', 'dead'});
    expect(result.analysisWarnings, isNotEmpty);
  });

  test(
    'third-party configurations are not mistaken for standard gen-l10n',
    () async {
      workspace.write(
        'pubspec.yaml',
        'name: runner_fixture\nflutter:\n  generate: true\nflutter_intl:\n  enabled: true\n',
      );
      workspace.write('lib/l10n/intl_en.arb', '{"hello":"Hello"}');
      expect((await analyze()).findings, isEmpty);
      workspace.write(
        'pubspec.yaml',
        'name: runner_fixture\nflutter:\n  generate: true\n',
      );
      workspace.write('slang.yaml', 'input_file_pattern: .arb\n');
      expect((await analyze()).findings, isEmpty);
    },
  );

  test('a broken secondary locale also fails closed', () async {
    writeL10n(workspace);
    workspace.write('lib/l10n/app_ja.arb', '{"@@locale":123,"used":"Used"}');
    await expectLater(analyze(), throwsA(isA<ResolvedAnalysisException>()));
  });

  test('metadata, Unicode, CRLF, escaped keys and stable IDs', () async {
    writeL10n(workspace, messages: {'used': 'Used', 'title': '日本語'});
    workspace.write(
      'lib/l10n/app_en.arb',
      '{\r\n  "@@locale": "en",\r\n  "used": "Used",\r\n  "@used": {"description":"注釈"},\r\n  "ti\\u0074le": "日本語"\r\n}\r\n',
    );
    final first = await analyze();
    final title = first.findings.singleWhere(
      (f) => f.stableId.endsWith('l10n:title'),
    );
    expect((title.line, title.column, title.length), (5, 3, 12));
    workspace.write(
      'lib/l10n/app_en.arb',
      '{"title":"Changed", "used":"Used"}',
    );
    expect(
      (await analyze()).findings
          .singleWhere((f) => f.stableId.endsWith('l10n:title'))
          .stableId,
      title.stableId,
    );
    final baseline = Baseline.fromFindings(
      first.findings,
      rootPath: workspace.path,
    );
    expect(baseline.contains(title, rootPath: workspace.path), isTrue);
  });

  test(
    'suppression uses ARB paths and names; repeated runs have no stale uses',
    () async {
      writeL10n(workspace);
      workspace.write('kareki-config.yaml', 'exclude:\n  names: [dead]\n');
      expect(keys(await analyze()), {'used'});
      workspace.write(
        'kareki-config.yaml',
        'exclude:\n  files: ["**/*.arb"]\n',
      );
      expect(keys(await analyze()), isEmpty);
      workspace.write('kareki-config.yaml', '{}');
      workspace.copyFixture(
        'runner/unused_l10n/suppression_uses_arb_paths_and_names_repeated_runs_have',
        'lib/main.dart',
      );
      expect(keys(await analyze()), {'dead'});
      workspace.copyFixture(
        'runner/unused_l10n/suppression_uses_arb_paths_and_names_repeated_runs_have',
        'lib/main.dart',
        variant: 'edit_2',
      );
      expect(keys(await analyze()), {'used', 'dead'});
    },
  );

  test(
    'rule disabled skips dedicated validation; other generators are not l10n',
    () async {
      writeL10n(workspace);
      workspace.write('lib/l10n/app_en.arb', '{"missing":"Missing"}');
      expect((await analyze(rules: {RuleId.unusedFile})).findings, isEmpty);
      workspace.write(
        'kareki-config.yaml',
        'ignore:\n  rules: [unused_l10n]\n',
      );
      expect((await analyze()).findings, isEmpty);
      workspace.dispose();
      workspace = TestWorkspace.create('kareki_not_l10n_');
      workspace.write(
        'pubspec.yaml',
        'name: runner_fixture\nflutter:\n  generate: true\n',
      );
      expect((await analyze()).findings, isEmpty);
    },
  );

  test('removing all template keys detects leftover generated API', () async {
    writeL10n(workspace);
    workspace.write('lib/l10n/app_en.arb', '{}');
    await expectLater(analyze(), throwsA(isA<ResolvedAnalysisException>()));
  });

  test('empty template needs no generated API', () async {
    writeL10n(workspace, messages: {});
    expect(keys(await analyze()), isEmpty);
  });

  for (final content in [
    '{',
    '[]',
    '{"used":"a","used":"b"}',
    '{"used":123}',
    '{"bad-key":"Bad"}',
  ]) {
    test('invalid ARB fails closed: $content', () async {
      writeL10n(workspace);
      workspace.write('lib/l10n/app_en.arb', content);
      await expectLater(analyze(), throwsA(isA<ResolvedAnalysisException>()));
    });
  }

  for (final config in [
    '[]',
    '[',
    'arb-dir: 123',
    'output-class: false',
    'nullable-getter: invalid',
    'output-localization-file: nested/output.dart',
    'output-dir: ../elsewhere',
    'template-arb-file: missing.arb',
    'synthetic-package: true',
  ]) {
    test(
      'invalid or unsupported configuration fails closed: $config',
      () async {
        writeL10n(workspace);
        workspace.write('l10n.yaml', config);
        await expectLater(analyze(), throwsA(isA<ResolvedAnalysisException>()));
      },
    );
  }

  for (final api in [
    '',
    'class Wrong {}',
    'abstract class AppLocalizations { String get used; }',
    'abstract class AppLocalizations { String get used; String get dead; String get stale; }',
  ]) {
    test('missing class or stale API fails closed: $api', () async {
      writeL10n(workspace);
      workspace.write('lib/l10n/app_localizations.dart', api);
      await expectLater(analyze(), throwsA(isA<ResolvedAnalysisException>()));
    });
  }
  test(
    'configured missing ARB directory fails before source analysis',
    () async {
      writeL10n(workspace);
      Directory(p.join(workspace.path, 'lib/l10n')).deleteSync(recursive: true);
      await expectLater(
        analyze(),
        throwsA(
          isA<ResolvedAnalysisException>().having(
            (e) => e.toString(),
            'diagnostics',
            contains('ARB directory is missing'),
          ),
        ),
      );
    },
  );

  test(
    'missing generated output fails before resolving its locale imports',
    () async {
      writeL10n(workspace);
      File(
        p.join(workspace.path, 'lib/l10n/app_localizations.dart'),
      ).deleteSync();
      await expectLater(
        analyze(),
        throwsA(
          isA<ResolvedAnalysisException>().having(
            (e) => e.toString(),
            'diagnostics',
            contains('Generated localization file is missing'),
          ),
        ),
      );
    },
  );

  test(
    'valid Dart without the configured generated class fails closed',
    () async {
      writeL10n(workspace);
      File(
        p.join(workspace.path, 'lib/l10n/app_localizations_en.dart'),
      ).deleteSync();
      workspace.copyFixture(
        'runner/unused_l10n/valid_dart_without_the_configured_generated_class_fails',
        'lib/l10n/app_localizations.dart',
      );
      await expectLater(
        analyze(),
        throwsA(
          isA<ResolvedAnalysisException>().having(
            (e) => e.toString(),
            'diagnostics',
            contains('Generated class AppLocalizations was not resolved'),
          ),
        ),
      );
    },
  );

  test(
    'escaping callbacks that return localization retain the resource family',
    () async {
      writeL10n(workspace);
      workspace.copyFixture(
        'runner/unused_l10n/escaping_callbacks_that_return_localization_retain_the',
        'lib/main.dart',
      );
      final result = await analyze();
      expect(keys(result), isEmpty);
      expect(result.analysisWarnings, contains(contains('unknown consumer')));
    },
  );

  test('DartDoc references do not count as translation uses', () async {
    writeL10n(workspace);
    workspace.copyFixture(
      'runner/unused_l10n/dartdoc_references_do_not_count_as_translation_uses',
      'lib/main.dart',
    );
    expect(keys(await analyze()), {'dead'});
  });

  test(
    'empty resolved input cannot publish unused keys for a known resource family',
    () async {
      writeL10n(workspace);
      final family = FlutterL10n.load(workspace.path, 'runner_fixture', {})!;
      await expectLater(
        ResolvedReachability.build(
          files: [],
          generatedPaths: {},
          entryPoints: EntryPointSet(
            entryPointPaths: {},
            keepAliveAnnotations: {},
          ),
          config: KarekiConfig.defaults(),
          packageRoots: {'runner_fixture': workspace.path},
          localizations: [family],
        ),
        throwsA(
          isA<ResolvedAnalysisException>().having(
            (e) => e.toString(),
            'diagnostics',
            contains('Generated localization APIs were not collected'),
          ),
        ),
      );
    },
  );
}
