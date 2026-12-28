import 'package:kareki/src/config/kareki_config.dart';
import 'package:kareki/src/doctor/doctor_runner.dart';
import 'package:kareki/src/model/finding.dart';
import 'package:kareki/src/runner.dart';
import 'package:test/test.dart';

import '../support/test_workspace.dart';

void main() {
  test(
    'reports only internal functions with local and direct test use',
    () async {
      final workspace = TestWorkspace.create('kareki_test_only_public_');
      addTearDown(workspace.dispose);
      workspace.writePubspec(devDependencies: {'meta'});
      workspace.write('lib/src/helpers.dart', '''
import 'package:meta/meta.dart' as meta;

part 'helpers_part.dart';

int run() => fromPart() + exported() + annotated() + shared() +
    productionOnly() + Service().helper() + ignored();
int sorted() => 1;
int exported() => 2;
@meta.visibleForTesting
int annotated() => 3;
int shared() => 4;
int productionOnly() => 5;
int testsOnly() => 6;
// kareki: ignore=test_only_public
int ignored() => 7;

class Service {
  int helper() => 8;
}
''');
      workspace.write('lib/src/helpers_part.dart', '''
part of 'helpers.dart';

int fromPart() => sorted();
''');
      workspace.write('lib/src/exports.dart', "export 'helpers.dart';\n");
      workspace.write('lib/client.dart', '''
export 'src/exports.dart' show exported;

int directlyImportable() => 1;
int publicOperation() => directlyImportable();
''');
      workspace.write('lib/src/consumer.g.dart', '''
import 'helpers.dart';

int generatedConsumer() => shared();
''');
      workspace.write('bin/main.dart', '''
import 'package:runner_fixture/client.dart';
import 'package:runner_fixture/src/helpers.dart';

void main() => print(run() + publicOperation());
''');
      workspace.write('test/helpers_test.dart', '''
import 'package:runner_fixture/client.dart';
import 'package:runner_fixture/src/helpers.dart';

void main() {
  print(sorted() + fromPart() + exported() + annotated() + shared() +
      testsOnly() + Service().helper() + directlyImportable() + ignored());
}
''');

      final config = KarekiConfig.load(workspace.path);
      final results = await KarekiRunner().analyzeVariants([
        RunRequest(rootPath: workspace.path, config: config),
        RunRequest(
          rootPath: workspace.path,
          config: config,
          enabledRules: {RuleId.testOnlyPublic},
        ),
      ]);

      expect(
        results.first.findings.map((finding) => finding.ruleId),
        isNot(contains(RuleId.testOnlyPublic)),
      );
      expect(
        results.last.findings.map((finding) => finding.message),
        unorderedEquals([contains("'sorted'"), contains("'fromPart'")]),
      );
      expect(
        results.last.findings
            .singleWhere((finding) => finding.message.contains("'fromPart'"))
            .filePath,
        endsWith('lib/src/helpers_part.dart'),
      );

      final doctor = await DoctorRunner().run(
        DoctorRequest(rootPath: workspace.path, config: config),
      );
      expect(doctor.analysisWarnings, isEmpty);
      expect(doctor.findings, isEmpty);
    },
  );

  test(
    'protects public API in alternate conditional export namespaces',
    () async {
      final workspace = TestWorkspace.create('kareki_test_only_public_export_');
      addTearDown(workspace.dispose);
      workspace.writePubspec();
      workspace.write('lib/runner_fixture.dart', '''
export 'src/stub.dart' if (dart.library.html) 'src/web.dart' show platform;
''');
      workspace.write('lib/src/stub.dart', 'int platform() => 1;\n');
      workspace.write('lib/src/web.dart', "export 'platform.dart';\n");
      workspace.write('lib/src/platform.dart', '''
int platform() => 2;
int run() => platform();
''');
      workspace.write('bin/main.dart', '''
import 'package:runner_fixture/src/platform.dart';

void main() => print(run());
''');
      workspace.write('test/platform_test.dart', '''
import 'package:runner_fixture/src/platform.dart';

void main() => print(platform());
''');

      final result = await KarekiRunner().run(
        RunRequest(
          rootPath: workspace.path,
          config: KarekiConfig.load(workspace.path),
          enabledRules: {RuleId.testOnlyPublic},
        ),
      );
      expect(result.findings, isEmpty);
    },
  );
}
