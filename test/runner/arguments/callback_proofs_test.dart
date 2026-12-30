import 'dart:io';

import 'package:kareki/kareki.dart';
import 'package:kareki/src/doctor/doctor_runner.dart';
import 'package:kareki/src/entry_points/entry_point_resolver.dart';
import 'package:kareki/src/reachability/resolved_reachability.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'scenario.dart';

void main() {
  final scenario = ArgumentScenario();

  test('empty resolved inputs have no inferred asset dependencies', () async {
    final result = await ResolvedReachability.build(
      files: [],
      generatedPaths: {},
      entryPoints: EntryPointSet(entryPointPaths: {}, keepAliveAnnotations: {}),
      config: KarekiConfig.defaults(),
      packageRoots: {},
      trackAssets: true,
    );
    expect(result.assetDependencies, isEmpty);
  });

  test(
    'runtime entry arguments are supplied but member homonyms are not',
    () async {
      scenario.workspace.applyFixture(
        'runner/resolved_arguments/runtime_entry_arguments_are_supplied_but_member_homonyms',
      );
      final result = await scenario.analyze();
      expect(result.analysisWarnings, isEmpty);
      expect(messages(result), isNot(contains(contains("'arguments'"))));
      expect(messages(result), contains(contains("'unused'")));
      expect(result.findings, hasLength(1));
    },
  );

  test('named main parameters are not treated as runtime arguments', () async {
    scenario.workspace.applyFixture(
      'runner/resolved_arguments/named_main_parameters_are_not_treated_as_runtime',
    );
    expect(
      messages(await scenario.analyze()),
      contains(contains("'argument'")),
    );
  });

  test(
    'optional argument states distinguish usage, scoped non-use and unknown',
    () async {
      scenario.source('''
void target({int? used, int? unknown}) {}
void closed({int? absent}) {}
''', 'target(used: 1); final callback = target; callback(); closed();');
      final files = [
        for (final name in ['lib/api.dart', 'bin/main.dart'])
          DeclarationCollector().collect(
            path: p.join(scenario.workspace.path, name),
            packageName: 'app',
            content: File(
              p.join(scenario.workspace.path, name),
            ).readAsStringSync(),
          ),
      ];
      Future<ResolvedReachability> resolve({required bool track}) =>
          ResolvedReachability.build(
            files: files,
            generatedPaths: {},
            entryPoints: EntryPointSet(
              entryPointPaths: {
                p.join(scenario.workspace.path, 'bin/main.dart'),
              },
              keepAliveAnnotations: {},
            ),
            config: KarekiConfig.defaults(),
            packageRoots: {'app': scenario.workspace.path},
            trackArguments: track,
          );
      final graph = await resolve(track: true);
      expect(
        {
          for (final e in graph.optionalArgumentStates.entries)
            e.key.name: e.value,
        },
        {
          'used': OptionalArgumentState.used,
          'unknown': OptionalArgumentState.unknown,
          'absent': OptionalArgumentState.unused,
        },
      );
      expect(
        (await resolve(track: false)).optionalArgumentStates.values,
        everyElement(OptionalArgumentState.unknown),
      );
      final result = await scenario.analyze();
      expect(messages(result), [contains("'absent'")]);
      expect(
        result.analysisWarnings.single,
        contains('Unproven parameters: named unknown'),
      );
    },
  );

  test(
    'immediate generic extension callbacks prove omitted optional arguments',
    () async {
      scenario.source('''
extension Scope<T> on T { R let<R>(R Function(T) transform) => transform(this); }
String decode(int data, [int registry = 0]) => data.toString() + registry.toString();
''', 'print(1.let(decode));');
      final result = await scenario.analyze();
      expect(messages(result), [
        contains("'registry'"),
      ], reason: result.analysisWarnings.join('\n'));
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'closed named callbacks provide usage proof even alongside another escape',
    () async {
      scenario.source('''
void target({int? used, int? missing}) {}
void consume({required void Function({int? used}) callback}) { callback.call(used: 1); }
''', 'consume(callback: (target)); final escaped = target; escaped();');
      final result = await scenario.analyze();
      expect(result.findings, isEmpty);
      expect(
        result.analysisWarnings.single,
        contains('Unproven parameters: named missing'),
      );
    },
  );

  test(
    'constructor tearoffs and implicit callables use exact static consumers',
    () async {
      scenario.source('''
class Product { Product.make(int data, [int registry = 0]) { print(registry); } }
class Callable { void call(int data, [int extra = 0]) {} }
class Consumer { static void consume(Object? Function(int) fn) { fn(1); } }
void invoke(void Function(int) fn) { fn(1); }
''', 'Consumer.consume(Product.make); invoke(Callable());');
      final result = await scenario.analyze();
      expect(
        messages(result),
        unorderedEquals([contains("'registry'"), contains("'extra'")]),
        reason: result.analysisWarnings.join('\n'),
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'any storage return forwarding mutation cast or capture prevents a proof',
    () async {
      final consumers = <String>[
        'saved = callback;',
        'return callback;',
        'forward(callback);',
        'callback = () {}; callback();',
        '(callback,) = (() {},); callback();',
        'for (callback in [() {}]) { callback(); }',
        'final local = () => callback(); local();',
        '(callback as dynamic)(value: 1);',
        'Function.apply(callback, [], {#value: 1});',
        'final alias = callback; alias();',
        'final tearoff = callback.call; tearoff();',
      ];
      for (final body in consumers) {
        scenario.source('''
Function? saved;
void target({int? value}) {}
void forward(Function fn) {}
Object? consume(void Function() callback) { $body return null; }
''', 'consume(target);');
        final result = await scenario.analyze();
        expect(result.findings, isEmpty, reason: body);
        expect(
          result.analysisWarnings.single,
          contains('target is uncertain'),
          reason: body,
        );
      }
    },
  );

  test('virtual asynchronous and dynamic consumers remain unknown', () async {
    for (final invocation in [
      'Base b = Child(); b.consume(target);',
      'asyncConsumer(target);',
      'dynamicConsumer(target);',
      'Future<void>.sync(target);',
    ]) {
      scenario.source('''
void target({int? value}) {}
class Base { void consume(void Function() callback) { callback(); } }
class Child extends Base { @override void consume(void Function() callback) { (callback as dynamic)(value: 1); } }
Future<void> asyncConsumer(void Function() callback) async { callback(); }
void dynamicConsumer(dynamic callback) { callback(); }
''', invocation);
      final result = await scenario.analyze();
      expect(result.findings, isEmpty);
      expect(result.analysisWarnings.single, contains('target is uncertain'));
    }
  });

  test(
    'doctor uses immediate callback proofs without discarding valid suppressions',
    () async {
      scenario.source('''
void target({int? used, int? absent}) { print(used); print(absent); }
void consume(void Function({int? used}) callback) { callback(used: 1); }
''', 'consume(target);');
      scenario.workspace.write(
        'kareki-config.yaml',
        'exclude:\n  parameter_names: [absent, used]\n',
      );
      final result = await DoctorRunner().analyze(scenario.doctorRequest());
      expect(result.analysisWarnings, isEmpty);
      expect(result.findings.map((f) => f.subject), ['used']);
    },
  );
}
