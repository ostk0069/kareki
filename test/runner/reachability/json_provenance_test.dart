import 'package:test/test.dart';

import 'scenario.dart';

void main() {
  final scenario = ReachabilityScenario();

  test('SDK JSON closed reads do not retain same-name index operators', () async {
    scenario.workspace.applyFixture(
      'runner/reachability/sdk_json_closed_reads_do_not_retain_same_name_index',
    );
    final result = await scenario.analyze();
    expect(result.analysisWarnings, isEmpty);
    expect(unused(result), contains(contains("'indexHelper'")));
  });

  test(
    'SDK JSON proof keeps real source and index argument references',
    () async {
      scenario.workspace.applyFixture(
        'runner/reachability/sdk_json_proof_keeps_real_source_and_index_argument',
      );
      final result = await scenario.analyze();
      expect(result.analysisWarnings, isEmpty);
      expect(unused(result), contains(contains("'indexHelper'")));
      expect(unused(result), isNot(contains(contains("'source'"))));
      expect(unused(result), isNot(contains(contains("'key'"))));
    },
  );

  test('JSON provenance rejects escape and mutation on any alias', () async {
    const cases = [
      "var root = jsonDecode('{}'); print(root['a'] as String);",
      "var root = jsonDecode('{}'); root = Candidate(); print(root['a']);",
      "final root = jsonDecode('{}'); consume(root); print(root['a'] as String);",
      "final root = jsonDecode('{}'); print(root['a'] as String); consume(root);",
      "final root = jsonDecode('{}'); final alias = root; consume(alias); print(root['a'] as String);",
      "final root = jsonDecode('{}'); final child = root['a']; child['b'] = Candidate(); print(root['a']['b']);",
      "final root = jsonDecode('{}'); root['a'] = Candidate(); print(root['a']['b']);",
      "final root = jsonDecode('{}'); root['a'] += 1; print(root['a'] as int);",
      "final root = jsonDecode('{}'); ++root['a']; print(root['a'] as int);",
      "final root = jsonDecode('{}'); root['a']++; print(root['a'] as int);",
      "final root = jsonDecode('{}'); final read = () => root['a'] as String; print(read());",
      "final root = jsonDecode('{}'); print(root['a'] as String); consume((root as Map).values);",
      "final root = jsonDecode('{}'); print(root['a'] as String); (root as Map).clear();",
      "final root = jsonDecode('{}'); consume(root['a']); print(root['b'] as String);",
      "final root = jsonDecode('{}'); saved = root; print(root['a'] as String);",
      "final root = jsonDecode('{}'); print(root['a'] as String); print((root as Candidate)[0]);",
      "final root = jsonDecode('{}'); print([root]); print(root['a'] as String);",
      "final root = jsonDecode('{}'); print(root['a'] as String); return root;",
      "final root = jsonDecode('{}'); root..['a'] = Candidate(); print(root['a'] as String);",
    ];
    for (final body in cases) {
      scenario.workspace.write('lib/api.dart', '''
import 'dart:convert';
dynamic saved;
void consume(dynamic value) {}
class Candidate { int operator [](Object key) => indexHelper(); }
int indexHelper() => 1;
dynamic run() { $body }
''');
      scenario.workspace.applyFixture(
        'runner/reachability/json_provenance_rejects_escape_and_mutation_on_any_alias',
      );
      final result = await scenario.analyze();
      expect(
        result.analysisWarnings,
        contains(contains('Unresolved reference "[]"')),
        reason: body,
      );
      expect(
        unused(result),
        isNot(contains(contains("'indexHelper'"))),
        reason: body,
      );
    }
  });

  test(
    'JSON provenance verifies declaration and the exact codec receiver',
    () async {
      const cases = [
        "sdk.jsonDecode('{}', reviver: (k, v) => Candidate())",
        "sdk.json.decode('{}', reviver: (k, v) => Candidate())",
        "sdk.jsonDecode('{}', reviver: null)",
        "sdk.JsonCodec(reviver: (k, v) => Candidate()).decode('{}')",
        "codec.decode('{}')",
        "decoder('{}')",
        "jsonDecode('{}')",
        "json.decode('{}')",
      ];
      for (final expression in cases) {
        scenario.workspace.write('lib/api.dart', '''
import 'dart:convert' as sdk;
class Candidate { int operator [](Object key) => indexHelper(); }
int indexHelper() => 1;
dynamic jsonDecode(String value) => Candidate();
class FakeCodec { dynamic decode(String value) => Candidate(); }
final json = FakeCodec();
void run() {
  final codec = sdk.JsonCodec(reviver: (k, v) => Candidate());
  final decoder = sdk.jsonDecode;
  final root = $expression;
  print(root['a'] as int);
}
''');
        scenario.workspace.applyFixture(
          'runner/reachability/json_provenance_verifies_declaration_and_the_exact_codec',
        );
        final result = await scenario.analyze();
        expect(
          result.analysisWarnings,
          contains(contains('Unresolved reference "[]"')),
          reason: expression,
        );
        expect(
          unused(result),
          isNot(contains(contains("'indexHelper'"))),
          reason: expression,
        );
      }
    },
  );
}
