// The imports are intentionally loaded only through their deferred prefixes.
// ignore_for_file: unused_import

import 'dart:io';

import 'package:kareki/kareki.dart' deferred as coverage00;
import 'package:kareki/src/assets/asset_usage.dart' deferred as coverage38;
import 'package:kareki/src/assets/flutter_assets.dart' deferred as coverage37;
import 'package:kareki/src/assets/flutter_colors.dart' deferred as coverage40;
import 'package:kareki/src/assets/non_dart_asset_usage.dart'
    deferred as coverage39;
import 'package:kareki/src/baseline/baseline.dart' deferred as coverage01;
import 'package:kareki/src/cli/cli.dart' deferred as coverage02;
import 'package:kareki/src/cli/doctor_cli.dart' deferred as coverage03;
import 'package:kareki/src/config/kareki_config.dart' deferred as coverage04;
import 'package:kareki/src/dependency/analysis_options_dependencies.dart'
    deferred as coverage27;
import 'package:kareki/src/dependency/builder_dependencies.dart'
    deferred as coverage36;
import 'package:kareki/src/dependency/flutter_asset_dependencies.dart'
    deferred as coverage28;
import 'package:kareki/src/dependency/native_plugin_dependencies.dart'
    deferred as coverage25;
import 'package:kareki/src/dependency/pub_dependency_checker.dart'
    deferred as coverage05;
import 'package:kareki/src/doctor/doctor_finding.dart' deferred as coverage06;
import 'package:kareki/src/doctor/doctor_reporter.dart' deferred as coverage07;
import 'package:kareki/src/doctor/doctor_runner.dart' deferred as coverage08;
import 'package:kareki/src/entry_points/entry_point_resolver.dart'
    deferred as coverage09;
import 'package:kareki/src/generated/flutter_localizations.dart'
    deferred as coverage26;
import 'package:kareki/src/l10n/ast_values.dart' deferred as coverage32;
import 'package:kareki/src/l10n/callable_origins.dart' deferred as coverage33;
import 'package:kareki/src/l10n/consumer_models.dart' deferred as coverage34;
import 'package:kareki/src/l10n/flutter_l10n.dart' deferred as coverage30;
import 'package:kareki/src/l10n/l10n_usage.dart' deferred as coverage31;
import 'package:kareki/src/model/declaration.dart' deferred as coverage10;
import 'package:kareki/src/model/finding.dart' deferred as coverage11;
import 'package:kareki/src/model/localization_usage.dart'
    deferred as coverage35;
import 'package:kareki/src/model/package_info.dart' deferred as coverage12;
import 'package:kareki/src/parser/declaration_collector.dart'
    deferred as coverage13;
import 'package:kareki/src/preset/builtin_presets.dart' deferred as coverage14;
import 'package:kareki/src/preset/preset.dart' deferred as coverage15;
import 'package:kareki/src/preset/preset_registry.dart' deferred as coverage16;
import 'package:kareki/src/reachability/analysis_work.dart'
    deferred as coverage41;
import 'package:kareki/src/reachability/external_decoder_models.dart'
    deferred as coverage24;
import 'package:kareki/src/reachability/json_value_origins.dart'
    deferred as coverage23;
import 'package:kareki/src/reachability/resolved_reachability.dart'
    deferred as coverage22;
import 'package:kareki/src/reachability/unused_file_detector.dart'
    deferred as coverage18;
import 'package:kareki/src/reporter/reporter.dart' deferred as coverage19;
import 'package:kareki/src/runner.dart' deferred as coverage20;
import 'package:kareki/src/workspace/dart_source_files.dart'
    deferred as coverage29;
import 'package:kareki/src/workspace/workspace_loader.dart'
    deferred as coverage21;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('coverage loads every Dart library under lib', () async {
    final libDirectory = Directory(p.join(Directory.current.path, 'lib'));
    final expectedLibraries = libDirectory
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => p.extension(file.path) == '.dart')
        .map(
          (file) => p
              .relative(file.path, from: libDirectory.path)
              .split(p.separator)
              .join('/'),
        )
        .toSet();

    final source = File(
      p.join('test', 'all_lib_files_coverage_test.dart'),
    ).readAsStringSync();
    final importedLibraries = RegExp(
      r"^import 'package:kareki/([^']+)'(?:\s+)deferred as coverage\d+;",
      multiLine: true,
    ).allMatches(source).map((match) => match.group(1)!).toSet();

    expect(
      importedLibraries,
      expectedLibraries,
      reason:
          'Keep the deferred imports in this test in sync with lib/**.dart '
          'so an untested library is still included in coverage.',
    );

    await Future.wait([
      coverage41.loadLibrary(),
      coverage40.loadLibrary(),
      coverage36.loadLibrary(),
      coverage37.loadLibrary(),
      coverage38.loadLibrary(),
      coverage39.loadLibrary(),
      coverage29.loadLibrary(),
      coverage30.loadLibrary(),
      coverage31.loadLibrary(),
      coverage32.loadLibrary(),
      coverage33.loadLibrary(),
      coverage34.loadLibrary(),
      coverage35.loadLibrary(),
      coverage27.loadLibrary(),
      coverage28.loadLibrary(),
      coverage00.loadLibrary(),
      coverage01.loadLibrary(),
      coverage02.loadLibrary(),
      coverage03.loadLibrary(),
      coverage04.loadLibrary(),
      coverage05.loadLibrary(),
      coverage06.loadLibrary(),
      coverage07.loadLibrary(),
      coverage08.loadLibrary(),
      coverage09.loadLibrary(),
      coverage10.loadLibrary(),
      coverage11.loadLibrary(),
      coverage12.loadLibrary(),
      coverage13.loadLibrary(),
      coverage14.loadLibrary(),
      coverage15.loadLibrary(),
      coverage16.loadLibrary(),
      coverage18.loadLibrary(),
      coverage19.loadLibrary(),
      coverage20.loadLibrary(),
      coverage21.loadLibrary(),
      coverage22.loadLibrary(),
      coverage23.loadLibrary(),
      coverage24.loadLibrary(),
      coverage25.loadLibrary(),
      coverage26.loadLibrary(),
    ]);
  });
}
