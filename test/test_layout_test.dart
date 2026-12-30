import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const _lineLimit = 550;

// Ratchet existing large test files down: a new test file may not exceed the
// limit; an existing one may shrink but not grow.
const _existingLargeFiles = {
  'test/runner/resolved_reachability_test.dart': 1187,
  'test/runner/resolved_arguments_test.dart': 904,
  'test/runner/unused_asset_test.dart': 724,
  'test/runner/resolved_external_callbacks_test.dart': 583,
};

Iterable<File> _testSources() => Directory('test')
    .listSync(recursive: true, followLinks: false)
    .whereType<File>()
    .where((file) {
      final path = p.posix.joinAll(p.split(file.path));
      return path.endsWith('.dart') && !path.startsWith('test/fixtures/');
    });

class _FixtureWrites extends RecursiveAstVisitor<void> {
  final violations = <String>[];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final name = node.methodName.name;
    final args = node.argumentList.arguments;
    if (name == 'copyFixture') {
      violations.add('Use a case-level fixture at offset ${node.offset}.');
    }
    if (name == 'write' && args.length == 2) {
      final path = args.first;
      final content = args.last;
      if (path is StringLiteral &&
          path.stringValue?.endsWith('.dart') == true &&
          content is StringLiteral &&
          content.stringValue != null) {
        violations.add(
          'Put static Dart source ${path.stringValue} in test_fixtures '
          'at offset ${node.offset}.',
        );
      }
    }
    super.visitMethodInvocation(node);
  }
}

List<String> _fixtureViolations(String source) {
  final visitor = _FixtureWrites();
  parseString(content: source, throwIfDiagnostics: false).unit.accept(visitor);
  return visitor.violations;
}

void main() {
  test('static Dart inputs use case-level fixtures', () {
    expect([
      for (final file in _testSources())
        for (final violation in _fixtureViolations(file.readAsStringSync()))
          '${file.path}: $violation',
    ], isEmpty);
  });

  test('fixture layout guard detects static source and individual copies', () {
    expect(
      _fixtureViolations(
        "void main() { workspace.write('lib/a.dart', 'void main() {}'); }",
      ),
      hasLength(1),
    );
    expect(
      _fixtureViolations(
        "void main() { workspace.copyFixture('case', 'lib/a.dart'); }",
      ),
      hasLength(1),
    );
    expect(
      _fixtureViolations(
        r"void main() { workspace.write('lib/a.dart', 'void f() => $value;'); "
        "workspace.applyFixture('case'); }",
      ),
      isEmpty,
    );
  });

  test('test source files do not grow beyond the size budget', () {
    final violations = <String>[];
    final stillLarge = <String>{};
    for (final file in _testSources()) {
      final path = p.posix.joinAll(p.split(file.path));
      final count = file.readAsLinesSync().length;
      if (count <= _lineLimit) continue;
      stillLarge.add(path);
      final limit = _existingLargeFiles[path] ?? _lineLimit;
      if (count > limit) {
        violations.add('$path has $count lines (limit $limit); split it.');
      }
    }
    expect(violations, isEmpty);
    expect(
      _existingLargeFiles.keys.toSet().difference(stillLarge),
      isEmpty,
      reason: 'Remove size exceptions after the file falls below the limit.',
    );
  });

  test('Dart fixture inputs belong to a workspace or named variant', () {
    final violations = <String>[];
    for (final entity in Directory(
      'test_fixtures',
    ).listSync(recursive: true, followLinks: false)) {
      final parts = p.split(entity.path);
      if (parts.contains('.dart_tool')) {
        violations.add('Generated configuration: ${entity.path}');
      } else if (entity is File && entity.path.endsWith('.dart')) {
        final workspace = parts.indexOf('workspace');
        final variant = parts.indexOf('variants');
        if (workspace < 0 && (variant < 0 || parts.length <= variant + 2)) {
          violations.add('Missing workspace or variant: ${entity.path}');
        }
      }
    }
    expect(violations, isEmpty);
  });
}
