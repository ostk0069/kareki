import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'test_fixture.dart';
import 'test_workspace.dart';

const _caseId = 'runner/reachability/abstract_getter/super_dispatch';

void main() {
  test(
    'fixture copies preserve bytes and isolate edits and package config',
    () {
      final original = File(
        p.join(fixtureDirectory(_caseId).path, 'bin', 'main.dart'),
      );
      final sourceBytes = original.readAsBytesSync();
      final first = TestWorkspace.fromFixture(_caseId);
      addTearDown(first.dispose);
      final second = TestWorkspace.fromFixture(_caseId);
      addTearDown(second.dispose);
      expect(first.path, isNot(second.path));

      final entry = File(p.join(first.path, 'bin', 'main.dart'));
      expect(entry.readAsBytesSync(), sourceBytes);
      first.write('bin/main.dart', '${original.readAsStringSync()}\n// edited');
      expect(original.readAsBytesSync(), sourceBytes);
      expect(
        File(p.join(second.path, 'bin', 'main.dart')).readAsBytesSync(),
        sourceBytes,
      );
      final config =
          jsonDecode(
                File(
                  p.join(first.path, '.dart_tool', 'package_config.json'),
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      final app = (config['packages'] as List)
          .cast<Map<String, dynamic>>()
          .singleWhere((package) => package['name'] == 'app');
      expect(app['rootUri'], Uri.directory(first.path).toString());
    },
  );

  test('named overlays replace only selected files', () {
    final base = TestWorkspace.fromFixture(_caseId);
    addTearDown(base.dispose);
    final overlay = TestWorkspace.fromFixture(
      _caseId,
      variant: 'explicit_this',
    );
    addTearDown(overlay.dispose);
    expect(
      File(p.join(overlay.path, 'bin', 'main.dart')).readAsStringSync(),
      contains('readThis()'),
    );
    expect(
      File(p.join(base.path, 'bin', 'main.dart')).readAsStringSync(),
      contains('readSuper()'),
    );
    expect(
      File(p.join(overlay.path, 'lib', 'api.dart')).readAsBytesSync(),
      File(p.join(base.path, 'lib', 'api.dart')).readAsBytesSync(),
    );
    base.applyFixture(_caseId, variant: 'explicit_this');
    expect(
      File(p.join(base.path, 'bin', 'main.dart')).readAsBytesSync(),
      File(p.join(overlay.path, 'bin', 'main.dart')).readAsBytesSync(),
    );
  });

  test('missing case or path traversal fails explicitly', () {
    expect(() => TestWorkspace.fromFixture('nonexistent'), throwsArgumentError);
    expect(() => TestWorkspace.fromFixture('../test'), throwsArgumentError);
    final workspace = TestWorkspace.fromFixture(_caseId);
    addTearDown(workspace.dispose);
    expect(
      () => workspace.applyFixture(_caseId, variant: '../workspace'),
      throwsArgumentError,
    );
  });
}
