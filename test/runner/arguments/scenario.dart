import 'dart:convert';

import 'package:kareki/kareki.dart';
import 'package:kareki/src/doctor/doctor_runner.dart';
import 'package:test/test.dart';

import '../../support/test_workspace.dart';

class ArgumentScenario {
  ArgumentScenario() {
    setUp(() {
      workspace = TestWorkspace.create('kareki_resolved_arguments_');
      workspace.writePubspec(name: 'app');
      workspace.write(
        '.dart_tool/package_config.json',
        jsonEncode({
          'configVersion': 2,
          'packages': [
            {
              'name': 'app',
              'rootUri': Uri.directory(workspace.path).toString(),
              'packageUri': 'lib/',
              'languageVersion': '3.10',
            },
          ],
        }),
      );
    });
    tearDown(() => workspace.dispose());
  }

  late TestWorkspace workspace;

  void source(String api, String main) {
    workspace.write('lib/api.dart', api);
    workspace.write(
      'bin/main.dart',
      "import 'package:app/api.dart';\nvoid main() { $main }\n",
    );
  }

  Future<RunResult> analyze() => KarekiRunner().analyze(
    RunRequest(
      rootPath: workspace.path,
      config: KarekiConfig.load(workspace.path),
      enabledRules: {RuleId.unusedParameterOptional},
    ),
  );
  DoctorRequest doctorRequest() => DoctorRequest(
    rootPath: workspace.path,
    config: KarekiConfig.load(workspace.path),
  );
}

Iterable<String> messages(RunResult result) =>
    result.findings.map((f) => f.message);
