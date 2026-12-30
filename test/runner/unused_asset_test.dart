import 'dart:convert';
import 'dart:io';

import 'package:kareki/kareki.dart';
import 'package:kareki/src/assets/flutter_assets.dart';
import 'package:kareki/src/assets/non_dart_asset_usage.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/test_workspace.dart';

void main() {
  late TestWorkspace workspace;
  setUp(() => workspace = TestWorkspace.create('kareki_assets_'));
  tearDown(() => workspace.dispose());

  void setup({String prefix = '', String name = 'runner_fixture'}) {
    workspace.write('${prefix}pubspec.yaml', '''
name: $name
environment:
  sdk: '>=3.10.0 <4.0.0'
flutter:
  assets:
    - assets/images/
    - path: assets/data.json
      flavors: [dev]
  fonts:
    - family: UsedFont
      fonts:
        - asset: fonts/regular.ttf
        - asset: fonts/bold.ttf
          weight: 700
    - family: DeadFont
      fonts:
        - asset: fonts/dead.ttf
''');
    for (final file in [
      'used.png',
      'dead.png',
      '2.0x/used.png',
      '3.0x/dead.png',
      'nested/not_bundled.png',
    ]) {
      workspace.write('${prefix}assets/images/$file', 'image');
    }
    workspace.write('${prefix}assets/data.json', '{}');
    workspace.write('${prefix}lib/gen/assets.gen.dart', r'''
// GENERATED CODE - DO NOT MODIFY BY HAND
// FlutterGen
class Assets {
  static const images = $AssetsImagesGen();
  static const data = 'assets/data.json';
}
class $AssetsImagesGen {
  const $AssetsImagesGen();
  AssetGenImage get used => const AssetGenImage('assets/images/used.png');
  AssetGenImage get dead => const AssetGenImage('assets/images/dead.png');
  List<AssetGenImage> get values => [used, dead];
}
class AssetGenImage {
  const AssetGenImage(this.path);
  final String path;
  Object image() => Object();
}
''');
    workspace.write('${prefix}lib/gen/fonts.gen.dart', '''
// GENERATED CODE - DO NOT MODIFY BY HAND
// FlutterGen
class FontFamily {
  static const usedFont = 'UsedFont';
  static const deadFont = 'DeadFont';
}
''');
  }

  Future<RunResult> analyze({Set<String>? packages, Set<String>? rules}) =>
      KarekiRunner().run(
        RunRequest(
          rootPath: workspace.path,
          config: KarekiConfig.load(workspace.path),
          enabledRules: rules ?? {RuleId.unusedAsset},
          includePackages: packages,
        ),
      );

  Set<String> unused(RunResult result) =>
      result.findings.map((f) => f.message).toSet();

  test(
    'individual FlutterGen image and font uses exclude generated literals',
    () async {
      setup();
      workspace.copyFixture(
        'runner/unused_asset/individual_fluttergen_image_and_font_uses_exclude',
        'lib/main.dart',
      );
      final result = await analyze();
      expect(unused(result), {
        "Unused asset 'assets/images/dead.png'.",
        "Unused asset 'assets/data.json'.",
        "Unused font family 'DeadFont'.",
      });
      expect(
        result.findings.every(
          (f) =>
              f.ruleId == RuleId.unusedAsset &&
              f.filePath.endsWith('pubspec.yaml') &&
              f.line > 0,
        ),
        isTrue,
      );
    },
  );

  test('imports alone retain no resources', () async {
    setup();
    workspace.copyFixture(
      'runner/unused_asset/imports_alone_retain_no_resources',
      'lib/main.dart',
    );
    expect((await analyze()).findings, hasLength(5));
  });

  test('values enumerations and raw string constants', () async {
    setup();
    workspace.copyFixture(
      'runner/unused_asset/values_enumerations_and_raw_string_constants',
      'lib/main.dart',
    );
    expect(unused(await analyze()), {"Unused font family 'DeadFont'."});
  });

  test('container escape conservatively retains its images', () async {
    setup();
    workspace.copyFixture(
      'runner/unused_asset/container_escape_conservatively_retains_its_images',
      'lib/main.dart',
    );
    expect(unused(await analyze()), {
      "Unused asset 'assets/data.json'.",
      "Unused font family 'DeadFont'.",
      "Unused font family 'UsedFont'.",
    });
  });

  test(
    'raw paths, constants, interpolation, tests and unreachable bodies count',
    () async {
      setup();
      workspace.copyFixture(
        'runner/unused_asset/raw_paths_constants_interpolation_tests_and_unreachable',
        'lib/main.dart',
      );
      workspace.copyFixture(
        'runner/unused_asset/raw_paths_constants_interpolation_tests_and_unreachable',
        'test/sample_test.dart',
      );
      expect(unused(await analyze()), {
        "Unused asset 'assets/images/dead.png'.",
        "Unused font family 'DeadFont'.",
      });
    },
  );

  test('direct resolution variant paths retain the logical image', () async {
    setup();
    workspace.copyFixture(
      'runner/unused_asset/direct_resolution_variant_paths_retain_the_logical_image',
      'lib/main.dart',
    );
    expect((await analyze()).findings, hasLength(4));
  });

  test('dynamic prefixes retain only matching assets with a warning', () async {
    setup();
    workspace.copyFixture(
      'runner/unused_asset/dynamic_prefixes_retain_only_matching_assets_with_a',
      'lib/main.dart',
    );
    final result = await analyze();
    expect(result.analysisWarnings, hasLength(1));
    expect(unused(result), {
      "Unused asset 'assets/data.json'.",
      "Unused font family 'DeadFont'.",
      "Unused font family 'UsedFont'.",
    });
  });

  test('workspace package identity and reporting filter', () async {
    workspace.writePubspec(name: 'root');
    workspace.write('melos.yaml', 'packages:\n  - .\n  - packages/*\n');
    setup(prefix: 'packages/a/', name: 'a');
    setup(prefix: 'packages/b/', name: 'b');
    workspace.copyFixture(
      'runner/unused_asset/workspace_package_identity_and_reporting_filter',
      'lib/main.dart',
    );
    final result = await analyze(packages: {'a'});
    expect(result.findings, hasLength(3));
    expect(result.findings.every((f) => f.packageName == 'a'), isTrue);
    expect((await analyze(packages: {'b'})).findings, hasLength(5));
  });

  test('package-qualified raw paths retain only their owner', () async {
    workspace.writePubspec(name: 'root');
    workspace.write('melos.yaml', 'packages:\n  - .\n  - packages/*\n');
    setup(prefix: 'packages/a/', name: 'a');
    setup(prefix: 'packages/b/', name: 'b');
    workspace.copyFixture(
      'runner/unused_asset/package_qualified_raw_paths_retain_only_their_owner',
      'lib/main.dart',
    );
    expect((await analyze(packages: {'a'})).findings, hasLength(3));
    expect((await analyze(packages: {'b'})).findings, hasLength(5));
  });

  test('exclude paths, names and ignore rules', () async {
    setup();
    workspace.copyFixture(
      'runner/unused_asset/exclude_paths_names_and_ignore_rules',
      'lib/main.dart',
    );
    workspace.write('kareki-config.yaml', '''
exclude:
  files: ['assets/images/**']
  names: [DeadFont, UsedFont]
''');
    expect(unused(await analyze()), {"Unused asset 'assets/data.json'."});
    workspace.write('kareki-config.yaml', 'ignore:\n  rules: [unused_asset]\n');
    expect((await analyze()).findings, isEmpty);
  });

  test('custom generated paths and names, patterns and package fonts', () async {
    setup();
    workspace.copyFixture(
      'runner/unused_asset/custom_generated_paths_and_names_patterns_and_package',
      'lib/custom/resources.dart',
    );
    workspace.copyFixture(
      'runner/unused_asset/custom_generated_paths_and_names_patterns_and_package',
      'lib/main.dart',
    );
    expect(unused(await analyze()), {
      "Unused asset 'assets/images/dead.png'.",
      "Unused asset 'assets/data.json'.",
      "Unused font family 'DeadFont'.",
    });
  });

  test(
    'explicit package argument disambiguates identical paths and fonts',
    () async {
      workspace.writePubspec(name: 'root');
      workspace.write('melos.yaml', 'packages: [., packages/*]');
      setup(prefix: 'packages/a/', name: 'a');
      setup(prefix: 'packages/b/', name: 'b');
      workspace.copyFixture(
        'runner/unused_asset/explicit_package_argument_disambiguates_identical_paths',
        'packages/b/lib/main.dart',
      );
      expect((await analyze(packages: {'a'})).findings, hasLength(3));
      expect((await analyze(packages: {'b'})).findings, hasLength(5));
    },
  );

  test(
    'generated font identity and package-qualified interpolation stay isolated',
    () async {
      workspace.writePubspec(name: 'root');
      workspace.write('melos.yaml', 'packages: [., packages/*]');
      setup(prefix: 'packages/a/', name: 'a');
      setup(prefix: 'packages/b/', name: 'b');
      workspace.copyFixture(
        'runner/unused_asset/generated_font_identity_and_package_qualified',
        'packages/b/lib/main.dart',
      );
      expect((await analyze(packages: {'a'})).findings, hasLength(3));
      expect((await analyze(packages: {'b'})).findings, hasLength(5));
    },
  );

  test('other generated sources remain consumers', () async {
    setup();
    workspace.copyFixture(
      'runner/unused_asset/other_generated_sources_remain_consumers',
      'lib/use.g.dart',
    );
    workspace.copyFixture(
      'runner/unused_asset/other_generated_sources_remain_consumers',
      'lib/main.dart',
    );
    expect((await analyze()).findings, hasLength(4));
  });

  test(
    'a FlutterGen mention in user code does not turn it into generated code',
    () async {
      setup();
      workspace.copyFixture(
        'runner/unused_asset/a_fluttergen_mention_in_user_code_does_not_turn_it_into',
        'lib/main.dart',
      );
      expect((await analyze()).findings, hasLength(4));
    },
  );

  test('unresolved sources fail closed', () async {
    setup();
    workspace.copyFixture(
      'runner/unused_asset/unresolved_sources_fail_closed',
      'lib/main.dart',
    );
    expect(analyze(), throwsA(isA<ResolvedAnalysisException>()));
  });

  test(
    'literal paths in workflows, native config and scripts retain resources',
    () async {
      setup();
      workspace.write(
        '.github/workflows/build.yml',
        'steps: ["cp assets/images/used.png output.png"]',
      );
      workspace.write(
        'native/config.json',
        '{"image":"assets/images/dead.png"}',
      );
      workspace.write('tool/package.sh', 'cp assets/data.json bundled.json');
      workspace.write('native/fonts.xml', '<font>fonts/regular.ttf</font>');
      final result = await analyze();
      expect(unused(result), {"Unused font family 'DeadFont'."});
    },
  );

  test(
    'registrations, caches, binary files and unrelated basenames do not retain assets',
    () async {
      setup();
      workspace.copyFixture(
        'runner/unused_asset/registrations_caches_binary_files_and_unrelated',
        'lib/main.dart',
      );
      workspace.write(
        '.dart_tool/cache/config.json',
        '{"path":"assets/images/used.png"}',
      );
      workspace.write('build/config.json', '{"path":"assets/images/dead.png"}');
      workspace.write('assets/image.png', 'assets/data.json');
      workspace.write('native/config.json', '{"image":"used.png"}');
      workspace.write('native/huge.json', 'x' * (1024 * 1024 + 1));
      expect((await analyze()).findings, hasLength(5));
    },
  );

  test('workflow paths resolve workspace-relative ownership', () async {
    workspace.writePubspec(name: 'root');
    workspace.write('melos.yaml', 'packages: [., packages/*]');
    setup(prefix: 'packages/a/', name: 'a');
    setup(prefix: 'packages/b/', name: 'b');
    workspace.write(
      '.github/workflows/build.yml',
      'steps: ["cp packages/a/assets/images/used.png out.png"]',
    );
    workspace.write(
      'packages/a/native/config.json',
      '{"image":"assets/images/dead.png"}',
    );
    expect((await analyze(packages: {'a'})).findings, hasLength(3));
    expect((await analyze(packages: {'b'})).findings, hasLength(5));
  });

  test('baseline/report metadata cannot count as resource usage', () async {
    setup();
    workspace.copyFixture(
      'runner/unused_asset/baseline_report_metadata_cannot_count_as_resource_usage',
      'lib/main.dart',
    );
    workspace.write(
      'reports/output.json',
      '{"tool":"kareki","findings":[{"message":"assets/images/used.png"}]}',
    );
    workspace.write(
      'reports/malformed.json',
      '{"tool":"kareki","findings": // assets/images/dead.png',
    );
    // A malformed report-shaped file remains ordinary source text.
    expect(unused(await analyze()), {
      "Unused asset 'assets/data.json'.",
      "Unused asset 'assets/images/used.png'.",
      "Unused font family 'UsedFont'.",
      "Unused font family 'DeadFont'.",
    });
  });

  test('large embedded SVG data is scanned without repeated backtracking', () {
    setup();
    workspace.write(
      'native/embedded.svg',
      '<svg><image href="data:image/png;base64,${'A' * 200000}"/><image href="assets/images/used.png"/></svg>',
    );
    final assets = FlutterAsset.load(workspace.path, 'runner_fixture');
    final used = NonDartAssetUsage.collect(workspace.path, assets);
    expect(used, {'runner_fixture|asset:assets/images/used.png'});
  }, timeout: const Timeout(Duration(seconds: 10)));

  test('quoted Unicode paths and file-relative native references', () async {
    workspace.write('pubspec.yaml', '''
name: runner_fixture
flutter:
  assets:
    - assets/日本 語.png
    - assets/sibling.png
''');
    workspace.write('assets/日本 語.png', 'image');
    workspace.write('assets/sibling.png', 'image');
    workspace.write('native/config.json', '{"image":"assets/日本 語.png"}');
    workspace.write('assets/native.svg', '<image href="sibling.png"/>');
    expect((await analyze()).findings, isEmpty);
  });

  test(
    'unreadable text consumers fail closed instead of reporting unused assets',
    () async {
      setup();
      workspace.copyFixture(
        'runner/unused_asset/unreadable_text_consumers_fail_closed_instead_of',
        'lib/main.dart',
      );
      workspace.write('native/invalid.json', '{}');
      File(
        p.join(workspace.path, 'native/invalid.json'),
      ).writeAsBytesSync([255]);
      expect(analyze(), throwsA(isA<ResolvedAnalysisException>()));
      expect((await analyze(rules: {RuleId.unusedFile})).findings, isEmpty);
    },
  );

  test('direct font-file loads retain their family', () async {
    setup();
    workspace.copyFixture(
      'runner/unused_asset/direct_font_file_loads_retain_their_family',
      'lib/main.dart',
    );
    expect(unused(await analyze()), {
      "Unused asset 'assets/data.json'.",
      "Unused asset 'assets/images/used.png'.",
      "Unused asset 'assets/images/dead.png'.",
      "Unused font family 'DeadFont'.",
    });
  });

  test('FlutterGen references survive a symlinked workspace root', () async {
    setup();
    workspace.copyFixture(
      'runner/unused_asset/fluttergen_references_survive_a_symlinked_workspace_root',
      'lib/main.dart',
    );
    final link = Link('${workspace.path}_link')..createSync(workspace.path);
    addTearDown(link.deleteSync);
    final result = await KarekiRunner().run(
      RunRequest(
        rootPath: link.path,
        config: KarekiConfig.load(link.path),
        enabledRules: {RuleId.unusedAsset},
      ),
    );
    expect(unused(result), {
      "Unused asset 'assets/images/dead.png'.",
      "Unused asset 'assets/data.json'.",
      "Unused font family 'UsedFont'.",
      "Unused font family 'DeadFont'.",
    });
  });

  test(
    'adjacent strings, parenthesized qualifiers and uncertain package properties',
    () async {
      setup();
      workspace.copyFixture(
        'runner/unused_asset/adjacent_strings_parenthesized_qualifiers_and_uncertain',
        'lib/main.dart',
      );
      final result = await analyze();
      expect(unused(result), {
        "Unused font family 'UsedFont'.",
        "Unused font family 'DeadFont'.",
      });
      expect(result.analysisWarnings.single, contains('Unknown asset package'));
    },
  );

  test('returning a generated directory retains its members', () async {
    setup();
    workspace.copyFixture(
      'runner/unused_asset/returning_a_generated_directory_retains_its_members',
      'lib/main.dart',
    );
    expect(unused(await analyze()), {
      "Unused asset 'assets/data.json'.",
      "Unused font family 'UsedFont'.",
      "Unused font family 'DeadFont'.",
    });
  });

  test('older generated headers and DartDoc references', () async {
    setup();
    for (final file in ['assets.gen.dart', 'fonts.gen.dart']) {
      final generated = File(p.join(workspace.path, 'lib/gen', file));
      generated.writeAsStringSync(
        generated.readAsStringSync().replaceAll('// FlutterGen\n', ''),
      );
    }
    workspace.copyFixture(
      'runner/unused_asset/older_generated_headers_and_dartdoc_references',
      'lib/main.dart',
    );
    expect(unused(await analyze()), {
      "Unused asset 'assets/data.json'.",
      "Unused asset 'assets/images/dead.png'.",
      "Unused font family 'DeadFont'.",
    });
  });

  test('AssetManifest API is recognized by resolved library identity', () async {
    setup();
    final external = TestWorkspace.create(
      'kareki_manifest_api_',
      bootstrap: false,
    );
    addTearDown(external.dispose);
    // Minimal SDK-independent protocol fixture; the unrelated workspace type
    // below ensures that an identifier name alone cannot retain resources.
    external.copyFixture(
      'runner/unused_asset/assetmanifest_api_is_recognized_by_resolved_library/external',
      'lib/src/services/asset_manifest.dart',
    );
    workspace.copyFixture(
      'runner/unused_asset/assetmanifest_api_is_recognized_by_resolved_library',
      'lib/main.dart',
    );
    final file = File(p.join(workspace.path, '.dart_tool/package_config.json'));
    final config = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    (config['packages'] as List).add({
      'name': 'flutter',
      'rootUri': external.directory.uri.toString(),
      'packageUri': 'lib/',
      'languageVersion': '3.10',
    });
    file.writeAsStringSync(jsonEncode(config));
    final result = await analyze();
    expect(unused(result), {
      "Unused font family 'UsedFont'.",
      "Unused font family 'DeadFont'.",
    });
    expect(result.analysisWarnings.single, contains('Asset manifest consumer'));
    workspace.copyFixture(
      'runner/unused_asset/assetmanifest_api_is_recognized_by_resolved_library',
      'lib/main.dart',
      variant: 'edit_2',
    );
    expect((await analyze()).findings, hasLength(5));
  });

  test('font-manifest enumeration retains all fonts with a warning', () async {
    setup();
    workspace.copyFixture(
      'runner/unused_asset/font_manifest_enumeration_retains_all_fonts_with_a',
      'lib/main.dart',
    );
    final result = await analyze();
    expect(
      result.findings.where(
        (finding) => finding.message.contains('font family'),
      ),
      isEmpty,
    );
    expect(result.analysisWarnings.single, contains('Font manifest consumer'));
  });

  test(
    'asset-manifest enumeration retains assets without retaining fonts',
    () async {
      setup();
      workspace.copyFixture(
        'runner/unused_asset/asset_manifest_enumeration_retains_assets_without',
        'lib/main.dart',
      );
      final result = await analyze();
      expect(unused(result), {
        "Unused font family 'UsedFont'.",
        "Unused font family 'DeadFont'.",
      });
      expect(
        result.analysisWarnings.single,
        contains('Asset manifest consumer'),
      );
    },
  );

  for (final mode in [
    'call',
    'constructor',
    'import',
    'comment',
    'other_manifest',
  ]) {
    test('external font-manifest consumer: $mode', () async {
      setup();
      final external = TestWorkspace.create(
        'kareki_font_consumer_',
        bootstrap: false,
      );
      addTearDown(external.dispose);
      external.write('pubspec.yaml', 'name: manifest_reader');
      external.copyFixture(
        'runner/unused_asset/external_font_manifest_consumer_mode/external',
        'lib/reader.dart',
      );
      external.write('lib/src/fonts.dart', switch (mode) {
        'comment' => "// 'FontManifest.json'\nvoid loadFonts() {}",
        'other_manifest' => "void loadFonts() { print('OtherManifest.json'); }",
        _ => "void loadFonts() { print('FontManifest.json'); }",
      });
      workspace.write(
        'lib/main.dart',
        "import 'package:manifest_reader/reader.dart';\nvoid main() { ${mode == 'import'
            ? ''
            : mode == 'constructor'
            ? 'Reader();'
            : 'Reader().run();'} }",
      );
      final file = File(
        p.join(workspace.path, '.dart_tool/package_config.json'),
      );
      final config =
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      (config['packages'] as List).add({
        'name': 'manifest_reader',
        'rootUri': external.directory.uri.toString(),
        'packageUri': 'lib/',
        'languageVersion': '3.10',
      });
      file.writeAsStringSync(jsonEncode(config));
      final result = await analyze();
      final retained = {'call', 'constructor'}.contains(mode);
      expect(
        result.findings
            .where((finding) => finding.message.contains('font family'))
            .length,
        retained ? 0 : 2,
      );
      expect(result.analysisWarnings.isNotEmpty, retained);
    });
  }

  test(
    'a used font retains its faces also registered as general assets',
    () async {
      workspace.write('pubspec.yaml', '''
name: runner_fixture
flutter:
  assets: [fonts/]
  fonts:
    - family: Example
      fonts:
        - asset: fonts/regular.ttf
        - asset: fonts/bold.ttf
          weight: 700
''');
      workspace.write('fonts/regular.ttf', 'font');
      workspace.write('fonts/bold.ttf', 'font');
      workspace.copyFixture(
        'runner/unused_asset/a_used_font_retains_its_faces_also_registered_as_general',
        'lib/main.dart',
      );
      expect((await analyze()).findings, isEmpty);
    },
  );

  test('primitive const values do not hide unrelated images', () async {
    setup();
    workspace.copyFixture(
      'runner/unused_asset/primitive_const_values_do_not_hide_unrelated_images',
      'lib/main.dart',
    );
    expect((await analyze()).findings, hasLength(5));
  });

  test(
    'only-density images, nested registration, duplicates and an empty directory',
    () async {
      workspace.write('pubspec.yaml', '''
name: runner_fixture
flutter:
  assets:
    - assets/
    - assets/images/
    - assets/images/logo.png
    - assets/empty/
''');
      workspace.write('assets/2.0x/only.png', 'image');
      workspace.write('assets/images/3.0x/logo.png', 'image');
      Directory(
        p.join(workspace.path, 'assets/empty'),
      ).createSync(recursive: true);
      workspace.copyFixture(
        'runner/unused_asset/only_density_images_nested_registration_duplicates_and',
        'lib/main.dart',
      );
      expect(unused(await analyze()), {
        "Unused asset 'assets/only.png'.",
        "Unused asset 'assets/images/logo.png'.",
      });
    },
  );

  for (final invalid in [
    '  assets: {}',
    '  assets: [42]',
    '  assets: [{path: 42}]',
    '  assets: [../outside.png]',
    '  assets: [missing/]',
    '  fonts: {}',
    '  fonts: [42]',
    '  fonts: [{family: 42}]',
    '  fonts: [{family: "", fonts: [{asset: font.ttf}]}]',
    '  fonts: [{family: Example}]',
    '  fonts: [{family: Example, fonts: []}]',
    '  fonts: [{family: Example, fonts: [42]}]',
    '  fonts: [{family: Example, fonts: [{asset: 42}]}]',
    '  fonts: [{family: Example, fonts: [{asset: ../outside.ttf}]}]',
  ]) {
    test('invalid asset/font schema fails closed: $invalid', () async {
      workspace.write(
        'pubspec.yaml',
        'name: runner_fixture\nflutter:\n$invalid\n',
      );
      workspace.copyFixture(
        'runner/unused_asset/invalid_asset_font_schema_fails_closed_invalid',
        'lib/main.dart',
      );
      expect(analyze(), throwsA(isA<ResolvedAnalysisException>()));
      expect((await analyze(rules: {RuleId.unusedFile})).findings, isEmpty);
    });
  }

  test('no Dart sources reports all declared resources', () async {
    workspace.write('pubspec.yaml', '''
name: runner_fixture
flutter:
  assets: [assets/file.json]
''');
    expect(unused(await analyze()), {"Unused asset 'assets/file.json'."});
  });

  test(
    'malformed asset declarations fail closed only when rule enabled',
    () async {
      workspace.write(
        'pubspec.yaml',
        'name: runner_fixture\nflutter:\n  assets: [42]\n',
      );
      workspace.copyFixture(
        'runner/unused_asset/malformed_asset_declarations_fail_closed_only_when_rule',
        'lib/main.dart',
      );
      expect(analyze(), throwsA(isA<ResolvedAnalysisException>()));
      expect((await analyze(rules: {RuleId.unusedFile})).findings, isEmpty);
    },
  );
}
