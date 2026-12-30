import 'dart:io';

import 'package:analyzer/dart/analysis/features.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:test/test.dart';

import 'test_fixture.dart';
import 'test_package_config.dart';

export 'test_package_config.dart';

final String testLanguageVersion = Platform.version
    .split('.')
    .take(2)
    .join('.');
final bool supportsPrimaryConstructors =
    FeatureSet.fromEnableFlags2(
          sdkLanguageVersion: Version.parse('$testLanguageVersion.0'),
          // The public AnalysisContextCollection uses the SDK's released
          // features; parser-only experiment flags are not a resolved contract.
          flags: [],
        )
        .restrictToVersion(Version.parse('$testLanguageVersion.0'))
        .isEnabled(Feature.primary_constructors);

String fixturePath(String name) {
  final workspace = materializeFixture(name);
  addTearDown(workspace.dispose);
  return workspace.path;
}

/// Copy a legacy package fixture into a private, resolved sandbox.
TestWorkspace materializeFixture(String name) {
  final root = p.join(Directory.current.path, 'test', 'fixtures', name);
  final workspace = TestWorkspace.create('kareki_fixture_');
  try {
    copyFixtureDirectory(Directory(root), workspace.directory);
    configureTestPackages(workspace.path);
    return workspace;
  } catch (_) {
    workspace.dispose();
    rethrow;
  }
}

/// Disposable on-disk workspace for runner integration tests.
class TestWorkspace {
  TestWorkspace._(this.directory);

  factory TestWorkspace.create(String prefix, {bool bootstrap = true}) =>
      TestWorkspace._(
        Directory(
          Directory.systemTemp
              .createTempSync(prefix)
              .resolveSymbolicLinksSync(),
        ),
      )..bootstrap = bootstrap;

  /// Materialize an independent workspace before creating package_config.json.
  /// A variant overlays files once, before analysis begins.
  factory TestWorkspace.fromFixture(String caseId, {String? variant}) {
    final workspace = TestWorkspace.create('kareki_fixture_');
    try {
      copyFixtureDirectory(fixtureDirectory(caseId), workspace.directory);
      if (variant != null) {
        copyFixtureDirectory(
          fixtureDirectory(caseId, variant: variant),
          workspace.directory,
        );
      }
      configureTestPackages(workspace.path);
      return workspace;
    } catch (_) {
      workspace.dispose();
      rethrow;
    }
  }

  final Directory directory;
  bool bootstrap = true;

  String get path => directory.path;

  void write(String relativePath, String contents) {
    final file = File(p.join(path, relativePath));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(contents);
    if (bootstrap && p.basename(relativePath) == 'pubspec.yaml') {
      configureTestPackages(path);
    }
  }

  /// Apply an entire fixture or named overlay to an existing sandbox.
  /// Use this only when the test shares setup or deliberately changes files
  /// between analyses. A manifest change is bootstrapped once, after copying.
  void applyFixture(String caseId, {String? variant}) {
    final copiedPubspec = copyFixtureDirectory(
      fixtureDirectory(caseId, variant: variant),
      directory,
    );
    if (bootstrap && copiedPubspec) configureTestPackages(path);
  }

  void writePubspec({
    String name = 'runner_fixture',
    Set<String> dependencies = const {},
    Set<String> devDependencies = const {},
  }) {
    final dependencySection = _dependencySection('dependencies', dependencies);
    final devDependencySection = _dependencySection(
      'dev_dependencies',
      devDependencies,
    );
    write('pubspec.yaml', '''
name: $name
publish_to: none
environment:
  sdk: ">=3.10.0 <4.0.0"
$dependencySection$devDependencySection''');
  }

  void dispose() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  }

  String _dependencySection(String heading, Set<String> dependencies) {
    if (dependencies.isEmpty) return '';
    final entries = dependencies.toList()..sort();
    return '$heading:\n${entries.map((name) => '  $name: any').join('\n')}\n';
  }
}
