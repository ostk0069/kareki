import 'package:kareki/kareki.dart';
import 'package:test/test.dart';

import '../support/test_workspace.dart';

void main() {
  late TestWorkspace workspace;
  setUp(() => workspace = TestWorkspace.create('kareki_build_deps_'));
  tearDown(() => workspace.dispose());

  Future<RunResult> analyze({bool strict = false}) => KarekiRunner().analyze(
    RunRequest(
      rootPath: workspace.path,
      config: KarekiConfig.load(workspace.path),
      enabledRules: {RuleId.unusedPubDependency},
      strictDependencies: strict,
    ),
  );

  test(
    'options includes follow relative, package and transitive references',
    () async {
      workspace.writePubspec(
        name: 'app',
        dependencies: {'rules', 'unused'},
        devDependencies: {'transitive'},
      );
      workspace.write('vendor/rules/pubspec.yaml', 'name: rules\n');
      workspace.write('vendor/transitive/pubspec.yaml', 'name: transitive\n');
      workspace.write(
        'analysis_options.yaml',
        'include: config/options.yaml\n',
      );
      workspace.write(
        'config/options.yaml',
        'include: package:rules/options.yaml\n',
      );
      workspace.write(
        'vendor/rules/lib/options.yaml',
        'include: package:transitive/options.yaml\n',
      );
      workspace.write(
        'vendor/transitive/lib/options.yaml',
        'include: package:rules/options.yaml\n',
      );
      workspace.applyFixture(
        'runner/build_dependencies/options_includes_follow_relative_package_and_transitive',
      );
      final result = await analyze(strict: true);
      expect(result.findings.map((f) => f.stableId), ['pubdep|app|unused']);
    },
  );

  test(
    'resolved icon font use is package-scoped and works in dependency-only runs',
    () async {
      workspace.writePubspec(
        name: 'app',
        dependencies: {'flutter', 'font_assets', 'unused_font'},
      );
      workspace.write('vendor/flutter/pubspec.yaml', 'name: flutter\n');
      workspace.applyFixture(
        'runner/build_dependencies/resolved_icon_font_use_is_package_scoped_and_works_in',
      );
      final result = await analyze();
      expect(result.findings.map((f) => f.stableId), [
        'pubdep|app|unused_font',
      ]);
      workspace.applyFixture(
        'runner/build_dependencies/resolved_icon_font_use_is_package_scoped_and_works_in',
        variant: 'edit_2',
      );
      expect((await analyze()).findings.map((f) => f.stableId), [
        'pubdep|app|unused_font',
      ]);
      workspace.applyFixture(
        'runner/build_dependencies/resolved_icon_font_use_is_package_scoped_and_works_in',
        variant: 'edit_3',
      );
      expect((await analyze()).findings.map((f) => f.stableId), [
        'pubdep|app|font_assets',
        'pubdep|app|unused_font',
      ]);
    },
  );
}
