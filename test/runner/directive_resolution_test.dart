import 'package:kareki/src/config/kareki_config.dart';
import 'package:kareki/src/model/finding.dart';
import 'package:kareki/src/runner.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/test_workspace.dart';

void main() {
  late TestWorkspace workspace;

  setUp(() {
    workspace = TestWorkspace.create('kareki_directives_');
    workspace.writePubspec(dependencies: {'collection', 'meta'});
  });

  tearDown(() => workspace.dispose());

  test('conditional directives and parts do not produce false positives', () async {
    workspace.copyFixture(
      'runner/directive_resolution/conditional_directives_and_parts_do_not_produce_false',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/directive_resolution/conditional_directives_and_parts_do_not_produce_false',
      'lib/stub.dart',
    );
    workspace.copyFixture(
      'runner/directive_resolution/conditional_directives_and_parts_do_not_produce_false',
      'lib/browser.dart',
    );
    workspace.copyFixture(
      'runner/directive_resolution/conditional_directives_and_parts_do_not_produce_false',
      'lib/src/api_part.dart',
    );
    workspace.copyFixture(
      'runner/directive_resolution/conditional_directives_and_parts_do_not_produce_false',
      'bin/main.dart',
    );

    final result = await KarekiRunner().run(
      RunRequest(
        rootPath: workspace.path,
        config: KarekiConfig.load(workspace.path),
      ),
    );
    final unusedFiles = result.findings
        .where((finding) => finding.ruleId == RuleId.unusedFile)
        .map((finding) => p.basename(finding.filePath));

    expect(unusedFiles, isNot(contains('stub.dart')));
    expect(unusedFiles, isNot(contains('browser.dart')));
    expect(unusedFiles, isNot(contains('api_part.dart')));
    expect(
      result.findings.where(
        (finding) => finding.ruleId == RuleId.unusedPubDependency,
      ),
      isEmpty,
    );
  });
}
