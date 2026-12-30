import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'scenario.dart';

void main() {
  final scenario = AssetScenario();

  test('workspace package identity and reporting filter', () async {
    scenario.workspace.writePubspec(name: 'root');
    scenario.workspace.write(
      'melos.yaml',
      'packages:\n  - .\n  - packages/*\n',
    );
    scenario.setup(prefix: 'packages/a/', name: 'a');
    scenario.setup(prefix: 'packages/b/', name: 'b');
    scenario.workspace.applyFixture(
      'runner/unused_asset/workspace_package_identity_and_reporting_filter',
    );
    final result = await scenario.analyze(packages: {'a'});
    expect(result.findings, hasLength(3));
    expect(result.findings.every((f) => f.packageName == 'a'), isTrue);
    expect((await scenario.analyze(packages: {'b'})).findings, hasLength(5));
  });

  test('package-qualified raw paths retain only their owner', () async {
    scenario.workspace.writePubspec(name: 'root');
    scenario.workspace.write(
      'melos.yaml',
      'packages:\n  - .\n  - packages/*\n',
    );
    scenario.setup(prefix: 'packages/a/', name: 'a');
    scenario.setup(prefix: 'packages/b/', name: 'b');
    scenario.workspace.applyFixture(
      'runner/unused_asset/package_qualified_raw_paths_retain_only_their_owner',
    );
    expect((await scenario.analyze(packages: {'a'})).findings, hasLength(3));
    expect((await scenario.analyze(packages: {'b'})).findings, hasLength(5));
  });

  test('exclude paths, names and ignore rules', () async {
    scenario.setup();
    scenario.workspace.applyFixture(
      'runner/unused_asset/exclude_paths_names_and_ignore_rules',
    );
    scenario.workspace.write('kareki-config.yaml', '''
exclude:
  files: ['assets/images/**']
  names: [DeadFont, UsedFont]
''');
    expect(unused(await scenario.analyze()), {
      "Unused asset 'assets/data.json'.",
    });
    scenario.workspace.write(
      'kareki-config.yaml',
      'ignore:\n  rules: [unused_asset]\n',
    );
    expect((await scenario.analyze()).findings, isEmpty);
  });

  test(
    'explicit package argument disambiguates identical paths and fonts',
    () async {
      scenario.workspace.writePubspec(name: 'root');
      scenario.workspace.write('melos.yaml', 'packages: [., packages/*]');
      scenario.setup(prefix: 'packages/a/', name: 'a');
      scenario.setup(prefix: 'packages/b/', name: 'b');
      scenario.workspace.applyFixture(
        'runner/unused_asset/explicit_package_argument_disambiguates_identical_paths',
      );
      expect((await scenario.analyze(packages: {'a'})).findings, hasLength(3));
      expect((await scenario.analyze(packages: {'b'})).findings, hasLength(5));
    },
  );

  test(
    'generated font identity and package-qualified interpolation stay isolated',
    () async {
      scenario.workspace.writePubspec(name: 'root');
      scenario.workspace.write('melos.yaml', 'packages: [., packages/*]');
      scenario.setup(prefix: 'packages/a/', name: 'a');
      scenario.setup(prefix: 'packages/b/', name: 'b');
      scenario.workspace.applyFixture(
        'runner/unused_asset/generated_font_identity_and_package_qualified',
      );
      expect((await scenario.analyze(packages: {'a'})).findings, hasLength(3));
      expect((await scenario.analyze(packages: {'b'})).findings, hasLength(5));
    },
  );

  test(
    'literal paths in workflows, native config and scripts retain resources',
    () async {
      scenario.setup();
      scenario.workspace.write(
        '.github/workflows/build.yml',
        'steps: ["cp assets/images/used.png output.png"]',
      );
      scenario.workspace.write(
        'native/config.json',
        '{"image":"assets/images/dead.png"}',
      );
      scenario.workspace.write(
        'tool/package.sh',
        'cp assets/data.json bundled.json',
      );
      scenario.workspace.write(
        'native/fonts.xml',
        '<font>fonts/regular.ttf</font>',
      );
      final result = await scenario.analyze();
      expect(unused(result), {"Unused font family 'DeadFont'."});
    },
  );

  test(
    'registrations, caches, binary files and unrelated basenames do not retain assets',
    () async {
      scenario.setup();
      scenario.workspace.applyFixture(
        'runner/unused_asset/registrations_caches_binary_files_and_unrelated',
      );
      scenario.workspace.write(
        '.dart_tool/cache/config.json',
        '{"path":"assets/images/used.png"}',
      );
      scenario.workspace.write(
        'build/config.json',
        '{"path":"assets/images/dead.png"}',
      );
      scenario.workspace.write('assets/image.png', 'assets/data.json');
      scenario.workspace.write('native/config.json', '{"image":"used.png"}');
      scenario.workspace.write('native/huge.json', 'x' * (1024 * 1024 + 1));
      expect((await scenario.analyze()).findings, hasLength(5));
    },
  );

  test('workflow paths resolve workspace-relative ownership', () async {
    scenario.workspace.writePubspec(name: 'root');
    scenario.workspace.write('melos.yaml', 'packages: [., packages/*]');
    scenario.setup(prefix: 'packages/a/', name: 'a');
    scenario.setup(prefix: 'packages/b/', name: 'b');
    scenario.workspace.write(
      '.github/workflows/build.yml',
      'steps: ["cp packages/a/assets/images/used.png out.png"]',
    );
    scenario.workspace.write(
      'packages/a/native/config.json',
      '{"image":"assets/images/dead.png"}',
    );
    expect((await scenario.analyze(packages: {'a'})).findings, hasLength(3));
    expect((await scenario.analyze(packages: {'b'})).findings, hasLength(5));
  });

  test('baseline/report metadata cannot count as resource usage', () async {
    scenario.setup();
    scenario.workspace.applyFixture(
      'runner/unused_asset/baseline_report_metadata_cannot_count_as_resource_usage',
    );
    scenario.workspace.write(
      'reports/output.json',
      '{"tool":"kareki","findings":[{"message":"assets/images/used.png"}]}',
    );
    scenario.workspace.write(
      'reports/malformed.json',
      '{"tool":"kareki","findings": // assets/images/dead.png',
    );
    // A malformed report-shaped file remains ordinary source text.
    expect(unused(await scenario.analyze()), {
      "Unused asset 'assets/data.json'.",
      "Unused asset 'assets/images/used.png'.",
      "Unused font family 'UsedFont'.",
      "Unused font family 'DeadFont'.",
    });
  });

  test('quoted Unicode paths and file-relative native references', () async {
    scenario.workspace.write('pubspec.yaml', '''
name: runner_fixture
flutter:
  assets:
    - assets/日本 語.png
    - assets/sibling.png
''');
    scenario.workspace.write('assets/日本 語.png', 'image');
    scenario.workspace.write('assets/sibling.png', 'image');
    scenario.workspace.write(
      'native/config.json',
      '{"image":"assets/日本 語.png"}',
    );
    scenario.workspace.write(
      'assets/native.svg',
      '<image href="sibling.png"/>',
    );
    expect((await scenario.analyze()).findings, isEmpty);
  });

  test(
    'a used font retains its faces also registered as general assets',
    () async {
      scenario.workspace.write('pubspec.yaml', '''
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
      scenario.workspace.write('fonts/regular.ttf', 'font');
      scenario.workspace.write('fonts/bold.ttf', 'font');
      scenario.workspace.applyFixture(
        'runner/unused_asset/a_used_font_retains_its_faces_also_registered_as_general',
      );
      expect((await scenario.analyze()).findings, isEmpty);
    },
  );

  test('primitive const values do not hide unrelated images', () async {
    scenario.setup();
    scenario.workspace.applyFixture(
      'runner/unused_asset/primitive_const_values_do_not_hide_unrelated_images',
    );
    expect((await scenario.analyze()).findings, hasLength(5));
  });

  test(
    'only-density images, nested registration, duplicates and an empty directory',
    () async {
      scenario.workspace.write('pubspec.yaml', '''
name: runner_fixture
flutter:
  assets:
    - assets/
    - assets/images/
    - assets/images/logo.png
    - assets/empty/
''');
      scenario.workspace.write('assets/2.0x/only.png', 'image');
      scenario.workspace.write('assets/images/3.0x/logo.png', 'image');
      Directory(
        p.join(scenario.workspace.path, 'assets/empty'),
      ).createSync(recursive: true);
      scenario.workspace.applyFixture(
        'runner/unused_asset/only_density_images_nested_registration_duplicates_and',
      );
      expect(unused(await scenario.analyze()), {
        "Unused asset 'assets/only.png'.",
        "Unused asset 'assets/images/logo.png'.",
      });
    },
  );

  test('no Dart sources reports all declared resources', () async {
    scenario.workspace.write('pubspec.yaml', '''
name: runner_fixture
flutter:
  assets: [assets/file.json]
''');
    expect(unused(await scenario.analyze()), {
      "Unused asset 'assets/file.json'.",
    });
  });
}
