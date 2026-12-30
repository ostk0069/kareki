import 'package:kareki/kareki.dart';
import 'package:kareki/src/reachability/resolved_reachability.dart';
import 'package:test/test.dart';

import 'scenario.dart';

void main() {
  final scenario = ArgumentScenario();

  test('dynamic call still preserves same-name optional parameters', () async {
    scenario.source(
      'class Callable { void call({int? value}) {} }',
      'dynamic fn = Callable(); fn.call(value: 1);',
    );
    final result = await scenario.analyze();
    expect(result.findings, isEmpty);
    expect(
      result.analysisWarnings,
      contains(contains('Unresolved reference "call"')),
    );
    expect(result.analysisWarnings, contains(contains('call is uncertain')));
  });

  test(
    'show and hide do not escape functions while actual tear-offs still do',
    () async {
      scenario.source('''
void target({int? value}) { print(value); }
void hidden({int? value}) { print(value); }
void callback({int? value}) { print(value); }
''', 'target(); final fn = callback; fn(value: 1);');
      scenario.workspace.applyFixture(
        'runner/resolved_arguments/show_and_hide_do_not_escape_functions_while_actual_tear',
      );
      final result = await scenario.analyze();
      expect(
        messages(result),
        unorderedEquals([
          contains("'value' of 'target'"),
          contains("'value' of 'hidden'"),
        ]),
      );
      expect(result.analysisWarnings, hasLength(1));
      expect(result.analysisWarnings.single, contains('callback is uncertain'));
    },
  );

  test(
    'record fields do not make same-name optional arguments uncertain',
    () async {
      scenario.source(
        '''
class A { void save({int? value}) { print(value); } }
void callback({int? value}) { print(value); }
''',
        '''
A().save();
final row = (save: callback,);
row.save(value: 1);
''',
      );
      final result = await scenario.analyze();
      expect(
        messages(result),
        unorderedEquals([contains("'value' of 'A.save'")]),
      );
      expect(
        result.analysisWarnings,
        isNot(contains(contains('Unresolved reference "save"'))),
      );
      expect(
        result.analysisWarnings,
        isNot(contains(contains(' save is uncertain'))),
      );
      // The actual callback still escapes through the record value; its
      // parameter must not be reported unused on the basis of indirect calls.
      expect(
        result.analysisWarnings,
        contains(contains('callback is uncertain')),
      );
    },
  );

  test(
    'named and positional arguments distinguish same-name methods and generic substitutions',
    () async {
      scenario.source(
        '''
class A<T> { void save({T? value}) { print(value); } void send(int a, [int? extra]) { print(extra); } }
class B { void save({int? value}) { print(value); } void send(int a, [int? extra]) { print(extra); } }
''',
        'A<int>().save(value: 1); A<String>().save(); B().save(); A<int>().send(1, 2); B().send(1);',
      );
      final result = await scenario.analyze();
      expect(
        messages(result),
        unorderedEquals([
          contains("'value' of 'B.save'"),
          contains("'extra' of 'B.send'"),
        ]),
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'constructors, dot shorthand, annotation and enum arguments resolve to exact declarations',
    () async {
      scenario.source('''
class A { A({int? value}) { print(value); } A.named({int? value}) { print(value); } }
class B { B({int? value}) { print(value); } B.named({int? value}) { print(value); } }
A build() => .new(value: 1);
A named() => .named(value: 1);
class Tag { final int? stored; const Tag({int? value}) : stored = value; }
@Tag(value: 1) void tagged() {}
enum Choice { one(value: 1); final int? stored; const Choice({int? value}) : stored = value; }
''', 'build(); named(); B(); B.named(); tagged(); print(Choice.one);');
      final result = await scenario.analyze();
      expect(
        messages(result),
        unorderedEquals([contains("'B()'"), contains("'B.named'")]),
      );
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'callable objects and parenthesized invocations preserve passed arguments',
    () async {
      scenario.source(
        '''
class Callable { void call({int? value}) { print(value); } }
void save({int? value}) { print(value); }
''',
        'final callable = Callable(); callable(value: 1); Callable()(value: 1); (save)(value: 1);',
      );
      expect((await scenario.analyze()).findings, isEmpty);
    },
  );

  test(
    'prefixes, parts, extensions and generated callers do not merge homonyms',
    () async {
      scenario.source(
        "part 'piece.dart';\nvoid save({int? value}) { print(value); }\nextension Ext on String { void send({int? value}) { print(value); } }",
        "'a'.send(value: 1);",
      );
      scenario.workspace.applyFixture(
        'runner/resolved_arguments/prefixes_parts_extensions_and_generated_callers_do_not',
      );
      final result = await scenario.analyze();
      expect(result.findings.single.filePath, endsWith('other.dart'));
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'implicit callable tear-offs with closed consumers prove passed arguments',
    () async {
      scenario.source('''
class Callable { void call({int? value}) { print(value); } }
void consume(void Function({int? value}) callback) { callback(value: 1); }
''', 'consume(Callable());');
      final result = await scenario.analyze();
      expect(result.findings, isEmpty);
      expect(result.analysisWarnings, isEmpty);
    },
  );

  test(
    'virtual dispatch propagates only within actual override families',
    () async {
      scenario.source('''
abstract class Contract { void save({int? value}); }
class A implements Contract { void save({int? value}) { print(value); } }
class B { void save({int? value}) { print(value); } }
''', 'Contract a = A(); a.save(value: 1); B().save();');
      expect(messages(await scenario.analyze()).single, contains("'B.save'"));
    },
  );

  test(
    'explicit super, redirect and redirecting factory calls preserve forwarded arguments',
    () async {
      scenario.source('''
class Base { Base({int? value}) { print(value); } }
class A extends Base { A() : super(value: 1); A.other() : this(); }
abstract class Factory { factory Factory({int? value}) = Target; }
class Target implements Factory { Target({int? value}) { print(value); } }
class B { B.named({int? value}) { print(value); } B() : this.named(value: 1); }
''', 'A.other(); Factory(value: 1); B();');
      expect((await scenario.analyze()).findings, isEmpty);
    },
  );

  test(
    'function, method and constructor tear-offs protect their own optional parameters',
    () async {
      scenario.source(
        '''
void callback({int? value}) { print(value); }
void untouched({int? value}) { print(value); }
class A { A.named({int? value}) { print(value); } void save({int? value}) { print(value); } }
''',
        'final f = callback; f(value: 1); final constructor = A.named; final a = constructor(); final method = a.save; method();',
      );
      final result = await scenario.analyze();
      expect(messages(result).single, contains("'untouched'"));
      expect(result.analysisWarnings, contains(contains('Argument usage')));
    },
  );

  test(
    'dynamic calls and super formals retain uncertain argument usage with warnings',
    () async {
      scenario.source('''
class Base { Base({int? value}) { print(value); } }
class A extends Base { A({super.value}); void save({int? value}) { print(value); } }
class B { void save({int? value}) { print(value); } }
''', 'dynamic a = A(value: 1); a.save();');
      final result = await scenario.analyze();
      expect(result.findings, isEmpty);
      expect(result.analysisWarnings, contains(contains('Argument usage')));
    },
  );

  test(
    'conditional alternatives never suggest removing platform-specific optional parameters',
    () async {
      scenario.source(
        "export 'stub.dart' if (dart.library.html) 'web.dart';",
        'save(value: 1);',
      );
      scenario.workspace.applyFixture(
        'runner/resolved_arguments/conditional_alternatives_never_suggest_removing_platform',
      );
      expect((await scenario.analyze()).findings, isEmpty);
    },
  );

  test('optional-only mode still requires complete resolution', () async {
    scenario.source('void save({int? value}) {}', 'missing();');
    await expectLater(
      scenario.analyze(),
      throwsA(isA<ResolvedAnalysisException>()),
    );
  });
}
