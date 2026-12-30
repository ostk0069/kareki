import 'dart:convert';
import 'dart:io';

import 'package:kareki/kareki.dart';
import 'package:kareki/src/assets/flutter_assets.dart';
import 'package:kareki/src/assets/non_dart_asset_usage.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../support/test_workspace.dart';
import 'scenario.dart';

void main() {
  final scenario = AssetScenario();

  test('unresolved sources fail closed', () async {
    scenario.setup();
    scenario.workspace.applyFixture(
      'runner/unused_asset/unresolved_sources_fail_closed',
    );
    expect(scenario.analyze(), throwsA(isA<ResolvedAnalysisException>()));
  });

  test('large embedded SVG data is scanned without repeated backtracking', () {
    scenario.setup();
    scenario.workspace.write(
      'native/embedded.svg',
      '<svg><image href="data:image/png;base64,${'A' * 200000}"/><image href="assets/images/used.png"/></svg>',
    );
    final assets = FlutterAsset.load(scenario.workspace.path, 'runner_fixture');
    final used = NonDartAssetUsage.collect(scenario.workspace.path, assets);
    expect(used, {'runner_fixture|asset:assets/images/used.png'});
  }, timeout: const Timeout(Duration(seconds: 10)));

  test(
    'unreadable text consumers fail closed instead of reporting unused assets',
    () async {
      scenario.setup();
      scenario.workspace.applyFixture(
        'runner/unused_asset/unreadable_text_consumers_fail_closed_instead_of',
      );
      scenario.workspace.write('native/invalid.json', '{}');
      File(
        p.join(scenario.workspace.path, 'native/invalid.json'),
      ).writeAsBytesSync([255]);
      expect(scenario.analyze(), throwsA(isA<ResolvedAnalysisException>()));
      expect(
        (await scenario.analyze(rules: {RuleId.unusedFile})).findings,
        isEmpty,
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
      scenario.setup();
      final external = TestWorkspace.create(
        'kareki_font_consumer_',
        bootstrap: false,
      );
      addTearDown(external.dispose);
      external.write('pubspec.yaml', 'name: manifest_reader');
      external.applyFixture(
        'runner/unused_asset/external_font_manifest_consumer_mode/external',
      );
      external.write('lib/src/fonts.dart', switch (mode) {
        'comment' => "// 'FontManifest.json'\nvoid loadFonts() {}",
        'other_manifest' => "void loadFonts() { print('OtherManifest.json'); }",
        _ => "void loadFonts() { print('FontManifest.json'); }",
      });
      scenario.workspace.write(
        'lib/main.dart',
        "import 'package:manifest_reader/reader.dart';\nvoid main() { ${mode == 'import'
            ? ''
            : mode == 'constructor'
            ? 'Reader();'
            : 'Reader().run();'} }",
      );
      final file = File(
        p.join(scenario.workspace.path, '.dart_tool/package_config.json'),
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
      final result = await scenario.analyze();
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
      scenario.workspace.write(
        'pubspec.yaml',
        'name: runner_fixture\nflutter:\n$invalid\n',
      );
      scenario.workspace.applyFixture(
        'runner/unused_asset/invalid_asset_font_schema_fails_closed_invalid',
      );
      expect(scenario.analyze(), throwsA(isA<ResolvedAnalysisException>()));
      expect(
        (await scenario.analyze(rules: {RuleId.unusedFile})).findings,
        isEmpty,
      );
    });
  }

  test(
    'malformed asset declarations fail closed only when rule enabled',
    () async {
      scenario.workspace.write(
        'pubspec.yaml',
        'name: runner_fixture\nflutter:\n  assets: [42]\n',
      );
      scenario.workspace.applyFixture(
        'runner/unused_asset/malformed_asset_declarations_fail_closed_only_when_rule',
      );
      expect(scenario.analyze(), throwsA(isA<ResolvedAnalysisException>()));
      expect(
        (await scenario.analyze(rules: {RuleId.unusedFile})).findings,
        isEmpty,
      );
    },
  );
}
