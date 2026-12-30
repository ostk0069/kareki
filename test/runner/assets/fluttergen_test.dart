import 'dart:convert';
import 'dart:io';

import 'package:kareki/kareki.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../support/test_workspace.dart';
import 'scenario.dart';

void main() {
  final scenario = AssetScenario();

  test(
    'individual FlutterGen image and font uses exclude generated literals',
    () async {
      scenario.setup();
      scenario.workspace.applyFixture(
        'runner/unused_asset/individual_fluttergen_image_and_font_uses_exclude',
      );
      final result = await scenario.analyze();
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
    scenario.setup();
    scenario.workspace.applyFixture(
      'runner/unused_asset/imports_alone_retain_no_resources',
    );
    expect((await scenario.analyze()).findings, hasLength(5));
  });

  test('values enumerations and raw string constants', () async {
    scenario.setup();
    scenario.workspace.applyFixture(
      'runner/unused_asset/values_enumerations_and_raw_string_constants',
    );
    expect(unused(await scenario.analyze()), {
      "Unused font family 'DeadFont'.",
    });
  });

  test('container escape conservatively retains its images', () async {
    scenario.setup();
    scenario.workspace.applyFixture(
      'runner/unused_asset/container_escape_conservatively_retains_its_images',
    );
    expect(unused(await scenario.analyze()), {
      "Unused asset 'assets/data.json'.",
      "Unused font family 'DeadFont'.",
      "Unused font family 'UsedFont'.",
    });
  });

  test(
    'raw paths, constants, interpolation, tests and unreachable bodies count',
    () async {
      scenario.setup();
      scenario.workspace.applyFixture(
        'runner/unused_asset/raw_paths_constants_interpolation_tests_and_unreachable',
      );
      expect(unused(await scenario.analyze()), {
        "Unused asset 'assets/images/dead.png'.",
        "Unused font family 'DeadFont'.",
      });
    },
  );

  test('direct resolution variant paths retain the logical image', () async {
    scenario.setup();
    scenario.workspace.applyFixture(
      'runner/unused_asset/direct_resolution_variant_paths_retain_the_logical_image',
    );
    expect((await scenario.analyze()).findings, hasLength(4));
  });

  test('dynamic prefixes retain only matching assets with a warning', () async {
    scenario.setup();
    scenario.workspace.applyFixture(
      'runner/unused_asset/dynamic_prefixes_retain_only_matching_assets_with_a',
    );
    final result = await scenario.analyze();
    expect(result.analysisWarnings, hasLength(1));
    expect(unused(result), {
      "Unused asset 'assets/data.json'.",
      "Unused font family 'DeadFont'.",
      "Unused font family 'UsedFont'.",
    });
  });

  test('custom generated paths and names, patterns and package fonts', () async {
    scenario.setup();
    scenario.workspace.applyFixture(
      'runner/unused_asset/custom_generated_paths_and_names_patterns_and_package',
    );
    expect(unused(await scenario.analyze()), {
      "Unused asset 'assets/images/dead.png'.",
      "Unused asset 'assets/data.json'.",
      "Unused font family 'DeadFont'.",
    });
  });

  test('other generated sources remain consumers', () async {
    scenario.setup();
    scenario.workspace.applyFixture(
      'runner/unused_asset/other_generated_sources_remain_consumers',
    );
    expect((await scenario.analyze()).findings, hasLength(4));
  });

  test(
    'a FlutterGen mention in user code does not turn it into generated code',
    () async {
      scenario.setup();
      scenario.workspace.applyFixture(
        'runner/unused_asset/a_fluttergen_mention_in_user_code_does_not_turn_it_into',
      );
      expect((await scenario.analyze()).findings, hasLength(4));
    },
  );

  test('direct font-file loads retain their family', () async {
    scenario.setup();
    scenario.workspace.applyFixture(
      'runner/unused_asset/direct_font_file_loads_retain_their_family',
    );
    expect(unused(await scenario.analyze()), {
      "Unused asset 'assets/data.json'.",
      "Unused asset 'assets/images/used.png'.",
      "Unused asset 'assets/images/dead.png'.",
      "Unused font family 'DeadFont'.",
    });
  });

  test('FlutterGen references survive a symlinked workspace root', () async {
    scenario.setup();
    scenario.workspace.applyFixture(
      'runner/unused_asset/fluttergen_references_survive_a_symlinked_workspace_root',
    );
    final link = Link('${scenario.workspace.path}_link')
      ..createSync(scenario.workspace.path);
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
      scenario.setup();
      scenario.workspace.applyFixture(
        'runner/unused_asset/adjacent_strings_parenthesized_qualifiers_and_uncertain',
      );
      final result = await scenario.analyze();
      expect(unused(result), {
        "Unused font family 'UsedFont'.",
        "Unused font family 'DeadFont'.",
      });
      expect(result.analysisWarnings.single, contains('Unknown asset package'));
    },
  );

  test('returning a generated directory retains its members', () async {
    scenario.setup();
    scenario.workspace.applyFixture(
      'runner/unused_asset/returning_a_generated_directory_retains_its_members',
    );
    expect(unused(await scenario.analyze()), {
      "Unused asset 'assets/data.json'.",
      "Unused font family 'UsedFont'.",
      "Unused font family 'DeadFont'.",
    });
  });

  test('older generated headers and DartDoc references', () async {
    scenario.setup();
    for (final file in ['assets.gen.dart', 'fonts.gen.dart']) {
      final generated = File(p.join(scenario.workspace.path, 'lib/gen', file));
      generated.writeAsStringSync(
        generated.readAsStringSync().replaceAll('// FlutterGen\n', ''),
      );
    }
    scenario.workspace.applyFixture(
      'runner/unused_asset/older_generated_headers_and_dartdoc_references',
    );
    expect(unused(await scenario.analyze()), {
      "Unused asset 'assets/data.json'.",
      "Unused asset 'assets/images/dead.png'.",
      "Unused font family 'DeadFont'.",
    });
  });

  test('AssetManifest API is recognized by resolved library identity', () async {
    scenario.setup();
    final external = TestWorkspace.create(
      'kareki_manifest_api_',
      bootstrap: false,
    );
    addTearDown(external.dispose);
    // Minimal SDK-independent protocol fixture; the unrelated workspace type
    // below ensures that an identifier name alone cannot retain resources.
    external.applyFixture(
      'runner/unused_asset/assetmanifest_api_is_recognized_by_resolved_library/external',
    );
    scenario.workspace.applyFixture(
      'runner/unused_asset/assetmanifest_api_is_recognized_by_resolved_library',
    );
    final file = File(
      p.join(scenario.workspace.path, '.dart_tool/package_config.json'),
    );
    final config = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    (config['packages'] as List).add({
      'name': 'flutter',
      'rootUri': external.directory.uri.toString(),
      'packageUri': 'lib/',
      'languageVersion': '3.10',
    });
    file.writeAsStringSync(jsonEncode(config));
    final result = await scenario.analyze();
    expect(unused(result), {
      "Unused font family 'UsedFont'.",
      "Unused font family 'DeadFont'.",
    });
    expect(result.analysisWarnings.single, contains('Asset manifest consumer'));
    scenario.workspace.applyFixture(
      'runner/unused_asset/assetmanifest_api_is_recognized_by_resolved_library',
      variant: 'edit_2',
    );
    expect((await scenario.analyze()).findings, hasLength(5));
  });

  test('font-manifest enumeration retains all fonts with a warning', () async {
    scenario.setup();
    scenario.workspace.applyFixture(
      'runner/unused_asset/font_manifest_enumeration_retains_all_fonts_with_a',
    );
    final result = await scenario.analyze();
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
      scenario.setup();
      scenario.workspace.applyFixture(
        'runner/unused_asset/asset_manifest_enumeration_retains_assets_without',
      );
      final result = await scenario.analyze();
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
}
