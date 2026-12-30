import 'package:kareki/src/doctor/doctor_runner.dart';
import 'package:test/test.dart';

import 'scenario.dart';

void main() {
  final scenario = ArgumentScenario();

  test(
    'same-name consumers and unrecognized value expressions cannot share proofs',
    () async {
      scenario.source(
        '''
void target({int? value}) {}
void safeTarget({int? extra}) {}
Function? saved;
class Safe { static void consume(void Function() callback) { callback(); } }
class Unsafe { static void consume(void Function() callback) { saved = callback; } }
''',
        'Safe.consume(safeTarget); Unsafe.consume(target); Safe.consume(() => target());',
      );
      final result = await scenario.analyze();
      expect(messages(result), [
        contains("'extra'"),
      ], reason: result.analysisWarnings.join('\n'));
      expect(result.analysisWarnings.single, contains('target is uncertain'));
    },
  );

  test(
    'warnings identify unproven parameters and every function-value site',
    () async {
      scenario.source(
        '''
void target(int first, [int? used, int? missing]) {}
void named({int? used, int? missing}) {}
''',
        '''
target(0, 1); named(used: 1);
final a = target; final b = target; final c = named;
a(0); b(0); c();
''',
      );
      final result = await scenario.analyze();
      final positional = result.analysisWarnings.singleWhere(
        (w) => w.contains('target is uncertain'),
      );
      expect(
        positional,
        contains('Unproven parameters: positional 3 (missing)'),
      );
      expect(positional, contains('max positional 2'));
      expect(positional, contains('bin/main.dart:3:11'));
      expect(positional, contains('bin/main.dart:3:29'));
      expect(positional, contains('Function value:'));
      final named = result.analysisWarnings.singleWhere(
        (w) => w.contains('named is uncertain'),
      );
      expect(named, contains('Unproven parameters: named missing'));
      expect(named, contains('named used'));
      expect(result.findings, isEmpty);
      expect(
        (await scenario.analyze()).analysisWarnings,
        result.analysisWarnings,
      );
    },
  );

  test(
    'nullable calls and unused consumers map mixed argument positions',
    () async {
      scenario.source('''
void target({int? used, int? missing}) {}
void dropped({int? absent}) {}
void consume(int value, void Function({int? used})? callback, {required void Function() ignored}) {
  callback?.call(used: value);
}
''', 'consume(1, target, ignored: dropped);');
      final result = await scenario.analyze();
      expect(
        messages(result),
        unorderedEquals([contains("'missing'"), contains("'absent'")]),
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'conditional cast and stored callback expressions stay protected',
    () async {
      scenario.source(
        '''
void target({int? value}) {}
void consume(void Function() callback) { callback(); }
''',
        'final condition = DateTime.now().second == 0; consume(condition ? target : target); consume(target as void Function());',
      );
      final result = await scenario.analyze();
      expect(result.findings, isEmpty);
      expect(result.analysisWarnings.single, contains('target is uncertain'));
    },
  );

  test(
    'inferred function signatures do not prove the identity of a consumer',
    () async {
      scenario.source('''
void target({int? value}) {}
void safe(void Function() callback) { callback(); }
void unsafe(void Function() callback) { (callback as dynamic)(value: 1); }
''', 'var consumer = safe; consumer = unsafe; consumer(target);');
      final result = await scenario.analyze();
      expect(result.findings, isEmpty);
      expect(result.analysisWarnings.single, contains('target is uncertain'));
    },
  );

  test('uncertainty evidence follows actual override relationships', () async {
    scenario.source('''
class Base { void save({int? value}) {} }
class Child implements Base { void save({int? value}) {} }
''', 'Base object = Child(); final callback = object.save; callback();');
    final result = await scenario.analyze();
    expect(result.analysisWarnings, hasLength(2));
    for (final warning in result.analysisWarnings) {
      expect(warning, contains('Unproven parameters: named value'));
      expect(warning, contains('Function value:'));
      expect(warning, contains('bin/main.dart:2:'));
    }
  });

  test(
    'super formals map named generic arguments without protecting unrelated parameters',
    () async {
      scenario.source('''
class Base<T> { Base.named(int first, {T? value, int? extra}) { print(value); print(extra); } }
class Middle<T> extends Base<T> { Middle.named({super.value}) : super.named(0); }
class Child extends Middle<int> { Child({super.value}) : super.named(); }
''', 'Child(value: 1);');
      final result = await scenario.analyze();
      expect(
        messages(result),
        unorderedEquals([contains("'extra' of 'Base.named'")]),
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'positional super formals retain positions and inherited defaults',
    () async {
      scenario.source('''
class Base { Base(int requiredValue, [int forwarded = 1, int extra = 2]) { print(forwarded); print(extra); } }
class Child extends Base { Child(super.requiredValue, [super.renamed]); }
''', 'Child(0);');
      var result = await scenario.analyze();
      expect(
        messages(result),
        unorderedEquals([contains("'extra' of 'Base()'")]),
      );
      expect(result.analysisWarnings, isEmpty);
      scenario.workspace.applyFixture(
        'runner/resolved_arguments/positional_super_formals_retain_positions_and_inherited',
      );
      result = await scenario.analyze();
      expect(
        messages(result),
        unorderedEquals([contains("'extra' of 'Base()'")]),
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'known named and positional usage settles unused-argument questions despite escapes',
    () async {
      scenario.source(
        '''
void named({int? a, int? b}) { print(a); print(b); }
void positional(int requiredValue, [int? a, int? b]) { print(a); print(b); }
''',
        '''
named(a: 1); named(b: 2); positional(0, 1, 2);
final n = named; n(); final p = positional; p(0);
''',
      );
      final result = await scenario.analyze();
      expect(result.findings, isEmpty);
      expect(result.analysisWarnings, isEmpty);
      // A partially proven callable still protects its remaining parameters.
      scenario.workspace.applyFixture(
        'runner/resolved_arguments/known_named_and_positional_usage_settles_unused_argument',
      );
      final partial = await scenario.analyze();
      expect(partial.findings, isEmpty);
      expect(partial.analysisWarnings, hasLength(2));
      expect(
        partial.analysisWarnings,
        contains(contains('named is uncertain')),
      );
      expect(
        partial.analysisWarnings,
        contains(contains('positional is uncertain')),
      );
    },
  );

  test(
    'usage proofs propagate across real overrides before uncertainty is reported',
    () async {
      scenario.source(
        '''
abstract class Base { void save({int? value}); }
class Child implements Base { void save({int? value}) { print(value); } }
''',
        'Base instance = Child(); final fn = instance.save; fn(); Child().save(value: 1);',
      );
      final result = await scenario.analyze();
      expect(result.findings, isEmpty);
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'doctor can settle optional usage when every escaped parameter has direct evidence',
    () async {
      scenario.source(
        'void callback({int? value}) { print(value); }',
        'callback(value: 1); final fn = callback; fn();',
      );
      scenario.workspace.write(
        'kareki-config.yaml',
        'exclude:\n  parameter_names: [nonexistent]\n',
      );
      final result = await DoctorRunner().analyze(scenario.doctorRequest());
      expect(result.analysisWarnings, isEmpty);
      expect(result.findings.map((f) => f.subject), contains('nonexistent'));
    },
  );

  test(
    'null assertions cannot make homonymous constructor arguments uncertain',
    () async {
      scenario.source('''
class Used { final int? icon = 1; }
class Other { Other.icon({int? value}) { print(value); } }
''', 'print(Used().icon!); Other.icon();');
      final result = await scenario.analyze();
      expect(
        messages(result),
        unorderedEquals([contains("'value' of 'Other.icon'")]),
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'built-in function call preserves real callbacks but not homonymous call methods',
    () async {
      scenario.source(
        '''
void callback({int? value}) { print(value); }
class Unrelated { void call({int? value}) { print(value); } }
class Callable { void call({int? value}) { print(value); } }
''',
        '''
final fn = callback;
fn.call(value: 1);
Callable().call(value: 1);
''',
      );
      final result = await scenario.analyze();
      expect(
        messages(result),
        unorderedEquals([contains("'value' of 'Unrelated.call'")]),
      );
      expect(result.analysisWarnings, hasLength(1));
      expect(result.analysisWarnings.single, contains('callback is uncertain'));
    },
  );
}
