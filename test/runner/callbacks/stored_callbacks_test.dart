import 'package:test/test.dart';

import 'scenario.dart';

void main() {
  final scenario = CallbackScenario();

  test(
    'stored constructor callback collects third argument but retains fourth',
    () async {
      scenario.storedSources();
      final result = await scenario.analyze('''
$storedTarget
class Child extends Route { Child() : super(builder: stored); }
''', 'Child();');
      expect(result.findings, isEmpty);
      final warning = result.analysisWarnings.single;
      expect(warning, contains('Unproven parameters: positional 4 (barrier)'));
      expect(warning, isNot(contains('positional 3 (page)')));
      expect(warning, contains('max positional 3'));
      expect(warning, contains('potential field flow, not runtime execution'));
      expect(warning, contains('CustomType.builder:'));
      expect(warning, contains('/lib/invoke.dart:'));
    },
  );
  test(
    'stored field invocation arguments come from bodies, not typedefs',
    () async {
      scenario.storedSources(
        invocation: "import 'api.dart'; void ignore(Type type) {}",
      );
      final result = await scenario.analyze(
        storedTarget,
        'Route(builder: stored);',
      );
      expect(result.findings, isEmpty);
      expect(result.analysisWarnings.single, contains('positional 3 (page)'));
      expect(
        result.analysisWarnings.single,
        contains('positional 4 (barrier)'),
      );
      expect(
        result.analysisWarnings.single,
        isNot(contains('Callback invocation evidence')),
      );
    },
  );
  test(
    'stored named argument evidence keeps other escaped parameters unknown',
    () async {
      scenario.external.applyFixture(
        'runner/resolved_external_callbacks/stored_named_argument_evidence_keeps_other_escaped/external',
      );
      final result = await scenario.analyze(
        'int stored({int used = 0, int unknown = 0}) => used;',
        'Consumer(stored);',
      );
      expect(result.findings, isEmpty);
      expect(
        result.analysisWarnings.single,
        contains('Unproven parameters: named unknown'),
      );
      expect(result.analysisWarnings.single, contains('named used'));
    },
  );
  test(
    'stored evidence is conservative across instances and never proves non-use',
    () async {
      scenario.storedSources();
      final result = await scenario.analyze('''
$storedTarget
int other<T>(int a, int b, int c) => c;
''', 'Route(builder: stored); Route(builder: other);');
      expect(result.findings, isEmpty);
      expect(
        result.analysisWarnings.single,
        contains('positional 4 (barrier)'),
      );
    },
  );
  test(
    'stored constructor reassignment casts and captures invalidate transfers',
    () async {
      for (final body in [
        'builder = replacement; CustomType(builder: builder);',
        'CustomType(builder: builder); builder = replacement;',
        'CustomType(builder: builder as Builder);',
        'final run = () => CustomType(builder: builder); run();',
        '(builder,) = (replacement,); CustomType(builder: builder);',
      ]) {
        scenario.storedSources(
          dependency:
              '''
import 'invoke.dart';
typedef Builder = int Function<T>(int a, int b, int c);
abstract class Type {}
class CustomType implements Type { CustomType({this.builder}); final Builder? builder; }
int replacement<T>(int a, int b, int c) => 0;
class Route { Route({Builder? builder}) { $body } }
''',
        );
        final result = await scenario.analyze(
          storedTarget,
          'Route(builder: stored);',
        );
        expect(result.findings, isEmpty);
        expect(result.analysisWarnings.single, contains('positional 3 (page)'));
      }
    },
  );
  test(
    'same-named fields in unrelated owners do not exchange stored evidence',
    () async {
      scenario.external.applyFixture(
        'runner/resolved_external_callbacks/same_named_fields_in_unrelated_owners_do_not_exchange/external',
      );
      expectProtected(await scenario.analyze(target, 'Safe(target);'));
    },
  );
  test(
    'source changes and errors remove stored usage evidence on reanalysis',
    () async {
      scenario.storedSources();
      expect(
        (await scenario.analyze(
          storedTarget,
          'Route(builder: stored);',
        )).analysisWarnings.single,
        isNot(contains('positional 3 (page)')),
      );
      for (final invocation in [
        "import 'api.dart'; void ignore(Type type) {}",
        "import 'api.dart'; void invoke(CustomType type) { missing(); type.builder!.call<int>(1, 2, 3); }",
      ]) {
        scenario.storedSources(invocation: invocation);
        final result = await scenario.analyze(
          storedTarget,
          'Route(builder: stored);',
        );
        expect(result.analysisWarnings.single, contains('positional 3 (page)'));
      }
    },
  );
  test(
    'mutable fields and explicit getters are not stored callback evidence',
    () async {
      for (final declaration in [
        'class Consumer { Consumer(this.callback); int Function(int, {int optional}) callback; int invoke() => callback(1, optional: 7); }',
        'class Consumer { Consumer(int Function(int, {int optional}) callback); int Function(int, {int optional}) get callback => other; int invoke() => callback(1, optional: 7); } int other(int a, {int optional = 0}) => a;',
      ]) {
        scenario.external.write('lib/api.dart', declaration);
        expectProtected(await scenario.analyze(target, 'Consumer(target);'));
      }
    },
  );
  test(
    'all potentially supplied arguments are retained without an uncertainty warning',
    () async {
      scenario.external.applyFixture(
        'runner/resolved_external_callbacks/all_potentially_supplied_arguments_are_retained_without/external',
      );
      final result = await scenario.analyze(target, 'Consumer(target);');
      expect(result.findings, isEmpty);
      expect(result.analysisWarnings, isEmpty);
    },
  );
  test(
    'stored workspace constructors remain outside the external field flow',
    () async {
      final result = await scenario.analyze('''
$target
class Consumer {
  Consumer(this.callback);
  final int Function(int, {int optional}) callback;
  int invoke() => callback(1, optional: 7);
}
''', 'Consumer(target);');
      expectProtected(result);
    },
  );
  test('stored dependency scan budget fails conservatively', () async {
    final exports = StringBuffer();
    for (var index = 0; index < 129; index++) {
      scenario.external.write(
        'lib/extra$index.dart',
        'const value$index = $index;',
      );
      exports.writeln("export 'extra$index.dart';");
    }
    scenario.storedSources(dependency: '$exports\n$storedDependency');
    final result = await scenario.analyze(
      storedTarget,
      'Route(builder: stored);',
    );
    expect(result.findings, isEmpty);
    expect(result.analysisWarnings.single, contains('positional 3 (page)'));
    expect(
      result.analysisWarnings.single,
      isNot(contains('Callback invocation evidence')),
    );
  });
  test(
    'positional redirects super forwarding and part calls preserve identity',
    () async {
      scenario.external.applyFixture(
        'runner/resolved_external_callbacks/positional_redirects_super_forwarding_and_part_calls/external',
      );
      final result = await scenario.analyze(target, 'Route(0, target);');
      expect(result.findings, isEmpty);
      expect(result.analysisWarnings, isEmpty);
    },
  );
}
