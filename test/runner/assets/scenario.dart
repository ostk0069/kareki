import 'package:kareki/kareki.dart';
import 'package:test/test.dart';

import '../../support/test_workspace.dart';

class AssetScenario {
  AssetScenario() {
    setUp(() => workspace = TestWorkspace.create('kareki_assets_'));
    tearDown(() => workspace.dispose());
  }
  late TestWorkspace workspace;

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
}

Set<String> unused(RunResult result) =>
    result.findings.map((f) => f.message).toSet();
