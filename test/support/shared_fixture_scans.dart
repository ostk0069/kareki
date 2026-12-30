import 'package:kareki/kareki.dart';
import 'package:test/test.dart';

import 'test_workspace.dart';

/// Share scans of an immutable fixture within one test suite.
///
/// Unlike [TestWorkspace], this helper never exposes a writable workspace.
/// Each named rule selection is evaluated against the same source snapshot.
/// Cases that edit files or change the package scope must use a fresh
/// workspace instead.
class SharedFixtureScans {
  SharedFixtureScans(this._fixture, {required Map<String, Set<String>?> rules})
    : _rules = Map.unmodifiable({
        for (final entry in rules.entries)
          entry.key: entry.value == null
              ? null
              : Set<String>.unmodifiable(entry.value!),
      }) {
    tearDownAll(() => _workspace?.dispose());
  }

  final String _fixture;
  final Map<String, Set<String>?> _rules;
  TestWorkspace? _workspace;
  late final Future<Map<String, RunResult>> _results = _scan();

  Future<RunResult> result(String variant) async {
    if (!_rules.containsKey(variant)) {
      throw ArgumentError.value(
        variant,
        'variant',
        'Unknown reporting variant',
      );
    }
    return (await _results)[variant]!;
  }

  Future<Map<String, RunResult>> _scan() async {
    final workspace = _workspace = materializeFixture(_fixture);
    final config = KarekiConfig.load(workspace.path);
    final results = await KarekiRunner().analyzeVariants([
      for (final rules in _rules.values)
        RunRequest(
          rootPath: workspace.path,
          config: config,
          enabledRules: rules,
        ),
    ]);
    return {
      for (var i = 0; i < results.length; i++)
        _rules.keys.elementAt(i): results[i],
    };
  }
}
