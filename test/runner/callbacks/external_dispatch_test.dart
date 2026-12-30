import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'scenario.dart';

void main() {
  final scenario = CallbackScenario();

  test(
    'workspace sync generator proves direct invocation, not a callback escape',
    () async {
      expectProven(
        await scenario.analyze('''
$target
Iterable<int> local(int Function(int) callback) sync* { yield callback(1); }
''', 'print(local(target).toList());'),
      );
    },
  );
  test(
    'external generic sync generator body is resolved without a name model',
    () async {
      expectProven(
        await scenario.analyze(target, 'print(consume(target).toList());'),
      );
    },
  );
  test('real dartx mapNotNull proves constructor callback arguments', () async {
    expectProven(
      await scenario.analyze('''
class Product { Product.make(int value, {int optional = 0}) { print(optional); } }
''', 'print([1].mapNotNull(Product.make).toList());'),
    );
  });
  test(
    'external top-level static and extension consumers share the bounded proof',
    () async {
      scenario.external.applyFixture(
        'runner/resolved_external_callbacks/external_top_level_static_and_extension_consumers_share/external',
      );
      expectProven(
        await scenario.analyze(
          target,
          'consume(target); Consumer.run(target); 1.apply(target);',
        ),
      );
    },
  );
  test(
    'external part declarations are resolved in their owning library',
    () async {
      scenario.external.applyFixture(
        'runner/resolved_external_callbacks/external_part_declarations_are_resolved_in_their_owning/external',
      );
      expectProven(await scenario.analyze(target, 'consume(target);'));
    },
  );
  test(
    'external source changes are reanalyzed rather than trusting old approval',
    () async {
      expectProven(await scenario.analyze(target, 'consume(target);'));
      scenario.external.applyFixture(
        'runner/resolved_external_callbacks/external_source_changes_are_reanalyzed_rather_than/external',
      );
      expectProtected(await scenario.analyze(target, 'consume(target);'));
    },
  );
  test(
    'generator storage yield forwarding aliases and captures remain unknown',
    () async {
      for (final body in [
        'yield callback;',
        'yield* [callback];',
        'saved = callback; yield callback(1);',
        'forward(callback); yield callback(1);',
        'final alias = callback; yield alias(1);',
        'final invoke = () => callback(1); yield invoke();',
        '(callback as dynamic)(1, optional: 7);',
        'callback = (int value) => 1; yield callback(1);',
      ]) {
        scenario.external.write('lib/api.dart', '''
Function? saved;
void forward(Function callback) {}
Iterable<Object?> consume(int Function(int) callback) sync* { $body }
''');
        expectProtected(await scenario.analyze(target, 'consume(target);'));
      }
    },
  );
  test(
    'external async native and invalid bodies cannot establish non-use',
    () async {
      for (final declaration in [
        'Future<void> consume(int Function(int) callback) async { callback(1); }',
        'Stream<int> consume(int Function(int) callback) async* { yield callback(1); }',
        'external void consume(int Function(int) callback);',
        'void consume(int Function(int) callback) { missing(); callback(1); }',
      ]) {
        scenario.external.write('lib/api.dart', declaration);
        expectProtected(await scenario.analyze(target, 'consume(target);'));
      }
    },
  );
  test(
    'same-named external consumers keep separate parameter identities',
    () async {
      scenario.external.applyFixture(
        'runner/resolved_external_callbacks/same_named_external_consumers_keep_separate_parameter/external',
      );
      final result = await scenario.analyze('''
$target
int unknown(int value, {int extra = 0}) => extra;
''', 'Safe.consume(target); Unsafe.consume(unknown);');
      expect(result.findings.map((f) => f.message), [contains("'optional'")]);
      expect(result.analysisWarnings.single, contains('unknown is uncertain'));
    },
  );
  test(
    'resolved external calls retain actually supplied named arguments',
    () async {
      scenario.external.applyFixture(
        'runner/resolved_external_callbacks/resolved_external_calls_retain_actually_supplied_named/external',
      );
      final result = await scenario.analyze('''
int target(int value, {int used = 0, int absent = 0}) => used + absent;
''', 'consume(target);');
      expect(result.analysisWarnings, isEmpty);
      expect(result.findings.map((f) => f.message), [contains("'absent'")]);
    },
  );
  test(
    'BuiltList map remains virtual even when a normal factory is visible',
    () async {
      expectProtected(
        await scenario.analyze(
          target,
          'BuiltList<int> values = BuiltList<int>([1]); values.map(target);',
        ),
      );
    },
  );
  test(
    'virtual receiver evidence follows static field declarations only',
    () async {
      final result = await scenario.analyze(
        '''
$target
class Cup { Cup(this.labels); final BuiltList<int> labels; }
class Race { Race(this.cup); final Cup cup; }
''',
        'final race = Race(Cup(BuiltList<int>([1]))); race.cup.labels.map(target);',
      );
      expectProtected(result);
      final warning = result.analysisWarnings.single;
      expect(warning, contains('consumer dispatch: virtual'));
      expect(warning, contains('static consumer: BuiltList.map at '));
      expect(warning, contains('consumer receiver type: BuiltList<int>'));
      expect(
        warning,
        contains(
          'receiver references (static only, leaf to root): Cup.labels at ',
        ),
      );
      expect(warning, contains(' <- Race.cup at '));
      expect(warning, contains(' <- race at '));
      expect(
        warning,
        contains('concrete receiver and callback forwarding are unproven'),
      );
    },
  );
  test(
    'virtual consumer diagnostics support named parentheses and cascades',
    () async {
      final result = await scenario.analyze(
        '''
$target
class Consumer { void apply({required int Function(int) callback}) { callback(1); } }
''',
        'final consumer = Consumer(); consumer.apply(callback: (target)); consumer..apply(callback: target);',
      );
      expectProtected(result);
      expect(
        'consumer dispatch: virtual'.allMatches(result.analysisWarnings.single),
        hasLength(2),
      );
      expect(
        'consumer receiver type: Consumer'.allMatches(
          result.analysisWarnings.single,
        ),
        hasLength(2),
      );
    },
  );
  test(
    'receiver diagnostics do not copy source literals or claim cast origins',
    () async {
      final result = await scenario.analyze('''
$target
BuiltList<int> load(String value) => BuiltList<int>([1]);
''', "(load('private-value') as Iterable<int>).map(target);");
      expectProtected(result);
      final warning = result.analysisWarnings.single;
      expect(warning, contains('consumer receiver type: Iterable<int>'));
      expect(warning, isNot(contains('private-value')));
      expect(warning, isNot(contains('receiver references')));
    },
  );
  test(
    'super consumers remain protected without being labeled virtual',
    () async {
      final result = await scenario.analyze('''
$target
class Base { void apply(int Function(int) callback) { callback(1); } }
class Child extends Base { void run() { super.apply(target); } }
''', 'Child().run();');
      expectProtected(result);
      expect(
        result.analysisWarnings.single,
        isNot(contains('consumer dispatch: virtual')),
      );
    },
  );
  test(
    'redirecting factories and copyWith can retain custom BuiltList receivers',
    () async {
      final result = await scenario.analyze(
        '''
$target
abstract class Cup {
  factory Cup(BuiltList<int> labels) = _Cup;
  BuiltList<int> get labels;
  Cup copyWith({required BuiltList<int> labels});
}
class _Cup implements Cup {
  _Cup(this.labels);
  @override final BuiltList<int> labels;
  @override Cup copyWith({required BuiltList<int> labels}) => Cup(labels);
}
class Race { Race(this.cup); final Cup cup; }
class OtherList extends IterableBase<int> implements BuiltList<int> {
  @override Iterator<int> get iterator => [1].iterator;
  @override Iterable<T> map<T>(T Function(int) callback) =>
    [(callback as dynamic)(1, optional: 7) as T];
  @override dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
''',
        '''
final direct = Race(Cup(OtherList()));
print(direct.cup.labels.map(target).single);
final copied = Race(Cup(BuiltList<int>([1])).copyWith(labels: OtherList()));
print(copied.cup.labels.map(target).single);
''',
      );
      expectProtected(result);
      final run = await Process.run(Platform.resolvedExecutable, [
        '--packages=${p.join(scenario.workspace.path, '.dart_tool/package_config.json')}',
        p.join(scenario.workspace.path, 'bin/main.dart'),
      ]);
      expect(run.exitCode, 0, reason: '${run.stderr}');
      expect((run.stdout as String).trim(), '7\n7');
    },
  );
  test(
    'a BuiltList implementation can really supply an optional callback argument',
    () async {
      final result = await scenario.analyze('''
$target
class OtherList extends IterableBase<int> implements BuiltList<int> {
  @override Iterator<int> get iterator => [1].iterator;
  @override Iterable<T> map<T>(T Function(int) callback) =>
    [(callback as dynamic)(1, optional: 7) as T];
  @override dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
''', 'BuiltList<int> values = OtherList(); print(values.map(target).single);');
      expectProtected(result);
      final run = await Process.run(Platform.resolvedExecutable, [
        '--packages=${p.join(scenario.workspace.path, '.dart_tool/package_config.json')}',
        p.join(scenario.workspace.path, 'bin/main.dart'),
      ]);
      expect(run.exitCode, 0, reason: '${run.stderr}');
      expect((run.stdout as String).trim(), '7');
    },
  );
}
