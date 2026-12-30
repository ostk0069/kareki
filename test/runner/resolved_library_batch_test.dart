import 'dart:io';

import 'package:kareki/kareki.dart';
import 'package:kareki/src/entry_points/entry_point_resolver.dart';
import 'package:kareki/src/reachability/resolved_reachability.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/test_workspace.dart';

void main() {
  late TestWorkspace workspace;
  setUp(() {
    workspace = TestWorkspace.create('kareki_library_batch_');
    workspace.writePubspec();
    workspace.copyFixture(
      'runner/resolved_library_batch/setup',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/resolved_library_batch/setup',
      'lib/first.dart',
    );
    workspace.copyFixture(
      'runner/resolved_library_batch/setup',
      'lib/second.dart',
    );
  });
  tearDown(() => workspace.dispose());

  ParsedFile collect(String name) {
    final path = p.join(workspace.path, 'lib', name);
    return DeclarationCollector().collect(
      path: path,
      packageName: 'runner_fixture',
      content: File(path).readAsStringSync(),
    );
  }

  Future<ResolvedReachability> resolve(List<ParsedFile> files) =>
      ResolvedReachability.build(
        files: files,
        generatedPaths: {},
        entryPoints: EntryPointSet(
          entryPointPaths: {p.join(workspace.path, 'lib/api.dart')},
          keepAliveAnnotations: {},
        ),
        config: KarekiConfig.defaults(),
        packageRoots: {'runner_fixture': workspace.path},
        trackArguments: true,
      );

  test(
    'library and part first orders preserve identities and arguments',
    () async {
      final files = [
        collect('api.dart'),
        collect('first.dart'),
        collect('second.dart'),
      ];
      for (final order in [files, files.reversed.toList()]) {
        final result = await resolve(order);
        expect(
          result.reachable.map((d) => d.name),
          unorderedEquals(['main', 'first', 'second']),
        );
        expect(result.productionReachable, result.reachable);
        expect(result.warnings, isEmpty);
        final second = files.last.declarations.first;
        expect(
          result.optionalArgumentStates[second.optionalParameters.first],
          OptionalArgumentState.used,
        );
        expect(
          result.optionalArgumentStates[second.optionalParameters.last],
          OptionalArgumentState.unused,
        );
      }
    },
  );

  test('errors in sibling parts still fail the entire analysis', () async {
    workspace.copyFixture(
      'runner/resolved_library_batch/errors_in_sibling_parts_still_fail_the_entire_analysis',
      'lib/second.dart',
    );
    await expectLater(
      resolve([
        collect('api.dart'),
        collect('first.dart'),
        collect('second.dart'),
      ]),
      throwsA(
        isA<ResolvedAnalysisException>().having(
          (e) => e.diagnostics.join(),
          'diagnostics',
          contains('second.dart:2'),
        ),
      ),
    );
  });

  test(
    'units outside the collected scope do not add references or errors',
    () async {
      workspace.copyFixture(
        'runner/resolved_library_batch/units_outside_the_collected_scope_do_not_add_references',
        'lib/api.dart',
      );
      final result = await resolve([
        collect('first.dart'),
        collect('second.dart'),
      ]);
      expect(result.reachable, isEmpty);
      expect(result.warnings, isEmpty);
    },
  );

  test('a disappeared sibling part cannot produce partial findings', () async {
    final files = [
      collect('api.dart'),
      collect('first.dart'),
      collect('second.dart'),
    ];
    File(p.join(workspace.path, 'lib/second.dart')).deleteSync();
    await expectLater(
      resolve(files),
      throwsA(
        isA<ResolvedAnalysisException>().having(
          (e) => e.diagnostics.join(),
          'diagnostics',
          contains('second.dart: no resolved compilation unit'),
        ),
      ),
    );
  });

  test('orphan parts keep unit-level resolution and error checking', () async {
    workspace.copyFixture(
      'runner/resolved_library_batch/orphan_parts_keep_unit_level_resolution_and_error',
      'lib/api.dart',
    );
    workspace.copyFixture(
      'runner/resolved_library_batch/orphan_parts_keep_unit_level_resolution_and_error',
      'lib/first.dart',
    );
    final result = await resolve([collect('first.dart'), collect('api.dart')]);
    expect(result.reachable.map((d) => d.name), ['main']);
    expect(result.warnings, isEmpty);
    workspace.copyFixture(
      'runner/resolved_library_batch/orphan_parts_keep_unit_level_resolution_and_error',
      'lib/first.dart',
      variant: 'edit_2',
    );
    await expectLater(
      resolve([collect('first.dart'), collect('api.dart')]),
      throwsA(
        isA<ResolvedAnalysisException>().having(
          (e) => e.diagnostics.join(),
          'diagnostics',
          contains('first.dart:2'),
        ),
      ),
    );
  });

  test(
    'a part with nested options retains references in its owning context',
    () async {
      workspace.copyFixture(
        'runner/resolved_library_batch/a_part_with_nested_options_retains_references_in_its',
        'lib/api.dart',
      );
      workspace.write(
        'lib/nested/analysis_options.yaml',
        'analyzer:\n  exclude: [part.dart]\n',
      );
      workspace.copyFixture(
        'runner/resolved_library_batch/a_part_with_nested_options_retains_references_in_its',
        'lib/nested/part.dart',
      );
      final result = await resolve([
        collect('api.dart'),
        collect('nested/part.dart'),
      ]);
      expect(
        result.reachable.map((d) => d.name),
        unorderedEquals(['main', 'first']),
      );
      expect(result.warnings, isEmpty);
    },
  );
}
