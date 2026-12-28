/// Severity of a detection.
enum Severity {
  /// The finding represents something the user is expected to act on
  /// (delete, suppress, or otherwise resolve).
  warning,

  /// Diagnostic / metadata output that does not require action.
  info,
}

/// Rule identifiers emitted by kareki.
///
/// Constants are passed in CLI flags (`--rule <id>`), printed in
/// `Finding.ruleId`, and used in the `ignore.rules` config section.
abstract final class RuleId {
  /// A public or private declaration is unreachable from workspace entry points.
  static const String unusedElement = 'unused_element';

  /// A `.dart` file is not imported, parted, or exported from anywhere.
  static const String unusedFile = 'unused_file';

  /// A package declared in `pubspec.yaml` is never imported in source.
  static const String unusedPubDependency = 'unused_pub_dependency';

  /// A production declaration is only reachable from test entry points
  /// (e.g. `*_test.dart`, files under `test/` or `integration_test/`).
  /// The declaration exists in `lib/` source but is never consumed by
  /// production code — its tests are testing something nobody uses.
  static const String testOnlyUsed = 'test_only_used';

  /// A function that only needs library-external visibility for tests.
  /// Disabled unless explicitly selected.
  static const String testOnlyPublic = 'test_only_public';

  /// A parameter is declared by a function / method / named constructor
  /// but never referenced inside its body or initializers. Complements
  /// Dart's built-in `unused_element_parameter`, which only flags
  /// private optional parameters never passed at a call site — this
  /// rule covers required parameters, public APIs, and body-level
  /// non-use.
  static const String unusedParameter = 'unused_parameter';

  /// An optional parameter (named or positional optional) of a function
  /// / method / named constructor that is never passed by any call site
  /// across the entire workspace. The public / cross-package counterpart
  /// to Dart's built-in `unused_element_parameter`, which only inspects
  /// private optional parameters within a single library.
  static const String unusedParameterOptional = 'unused_parameter_optional';

  /// A gen-l10n template key has no resolved use outside its generated output.
  static const String unusedL10n = 'unused_l10n';

  /// A bundled Flutter asset, font family or XML color has no use outside FlutterGen.
  static const String unusedAsset = 'unused_asset';

  /// The complete set of rule ids emitted by kareki.
  static const Set<String> all = {
    unusedElement,
    unusedFile,
    unusedPubDependency,
    testOnlyUsed,
    testOnlyPublic,
    unusedParameter,
    unusedParameterOptional,
    unusedL10n,
    unusedAsset,
  };
}

/// A single detection result.
///
/// Findings are emitted from `KarekiRunner.run` inside `RunResult.findings`
/// and rendered via `Reporter`.
class Finding {
  /// Creates a finding. End-users normally consume [Finding] instances
  /// produced by `KarekiRunner`; this constructor exists for custom
  /// reporters / tests.
  Finding({
    required this.ruleId,
    required this.severity,
    required this.message,
    required this.packageName,
    required this.filePath,
    required this.line,
    required this.column,
    required this.length,
    required this.stableId,
  });

  /// One of [RuleId.all]. See [RuleId] for the canonical constants.
  final String ruleId;

  final Severity severity;

  /// Human-readable description of the finding.
  final String message;

  /// Name of the pub package the finding originates from.
  final String packageName;

  /// Absolute path of the source file the finding points at.
  final String filePath;

  /// 1-based line number of the finding location.
  final int line;

  /// 1-based column number of the finding location.
  final int column;

  /// Length of the offending source span, in characters. May be `0` for
  /// finding kinds that point at a whole file or pubspec entry.
  final int length;

  /// Stable identifier suitable for baseline diffs and SARIF
  /// `partialFingerprints`. Encodes package + file + symbol + kind so
  /// the same declaration produces the same id across runs even when
  /// surrounding lines are added or removed.
  final String stableId;
}
