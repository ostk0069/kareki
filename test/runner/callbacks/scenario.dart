import 'dart:convert';
import 'dart:io';

import 'package:kareki/kareki.dart';
import 'package:test/test.dart';

import '../../support/test_workspace.dart';

class CallbackScenario {
  CallbackScenario() {
    setUp(() {
      workspace = TestWorkspace.create('kareki_callback_app_');
      external = TestWorkspace.create('kareki_callback_dependency_');
      workspace.writePubspec(name: 'app');
      final configFile = File('.dart_tool/package_config.json').absolute;
      final config =
          jsonDecode(configFile.readAsStringSync()) as Map<String, dynamic>;
      workspace.write(
        '.dart_tool/package_config.json',
        jsonEncode({
          'configVersion': 2,
          'packages': [
            for (final value in config['packages'] as List<dynamic>)
              if ((value as Map<String, dynamic>)['name'] != 'kareki')
                {
                  ...value,
                  'rootUri': configFile.uri
                      .resolve(value['rootUri'] as String)
                      .toString(),
                },
            {
              'name': 'app',
              'rootUri': Uri.directory(workspace.path).toString(),
              'packageUri': 'lib/',
              'languageVersion': '3.10',
            },
            {
              'name': 'consumer',
              'rootUri': Uri.directory(external.path).toString(),
              'packageUri': 'lib/',
              'languageVersion': '3.10',
            },
          ],
        }),
      );
      external.applyFixture(
        'runner/resolved_external_callbacks/setup/external',
      );
    });

    tearDown(() {
      workspace.dispose();
      external.dispose();
    });
  }

  late TestWorkspace workspace;
  late TestWorkspace external;

  Future<RunResult> analyze(String declarations, String body) {
    workspace.write('lib/api.dart', '''
import 'dart:collection';
import 'package:consumer/api.dart';
import 'package:built_collection/built_collection.dart';
import 'package:dartx/dartx.dart';
$declarations
void run() { $body }
''');
    workspace.applyFixture('runner/resolved_external_callbacks/analyze');
    return KarekiRunner().analyze(
      RunRequest(
        rootPath: workspace.path,
        config: KarekiConfig.load(workspace.path),
        enabledRules: {RuleId.unusedParameterOptional},
      ),
    );
  }

  void storedSources({
    String dependency = storedDependency,
    String? invocation,
  }) {
    external.write('lib/api.dart', dependency);
    external.write(
      'lib/invoke.dart',
      invocation ??
          '''
import 'api.dart';
int invoke(Type type) => type is CustomType && type.builder != null
    ? type.builder!.call<String>(1, 2, 3) : 0;
''',
    );
  }
}

const target = 'int target(int value, {int optional = 0}) => optional;';
const storedTarget = '''
int stored<T>(int context, int child, [int? page, bool barrier = true]) => page ?? 0;
''';
const storedDependency = '''
import 'invoke.dart';
typedef Builder = int Function<T>(int context, int child, int page);
abstract class Type {
  factory Type.custom({Builder? builder}) = CustomType;
}
class CustomType implements Type {
  CustomType({this.builder});
  final Builder? builder;
}
class Route {
  Route({Builder? builder}) : type = Type.custom(builder: builder);
  final Type type;
}
''';
void expectProven(RunResult result) {
  expect(result.analysisWarnings, isEmpty);
  expect(result.findings.map((f) => f.message), [contains("'optional'")]);
}

void expectProtected(RunResult result) {
  expect(result.findings, isEmpty);
  expect(result.analysisWarnings.single, contains('target is uncertain'));
}
