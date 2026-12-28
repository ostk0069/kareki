import 'dart:io';

import 'package:args/args.dart';

import 'package:kareki/src/baseline/baseline.dart';
import 'package:kareki/src/cli/doctor_cli.dart';
import 'package:kareki/src/config/kareki_config.dart';
import 'package:kareki/src/model/finding.dart';
import 'package:kareki/src/reachability/resolved_reachability.dart';
import 'package:kareki/src/reporter/reporter.dart';
import 'package:kareki/src/runner.dart';
import 'package:path/path.dart' as p;

/// Entry point used by both `bin/kareki.dart` and tests.
Future<int> runCli(
  List<String> arguments, {
  required String workingDirectory,
}) async {
  if (arguments.isNotEmpty && arguments.first == 'doctor') {
    final code = await runDoctor(
      arguments.skip(1).toList(),
      workingDirectory: workingDirectory,
    );
    return code;
  }

  final parser = _buildArgParser();

  final ArgResults args;
  try {
    args = parser.parse(arguments);
  } on FormatException catch (e) {
    stderr.writeln('kareki: ${e.message}');
    stderr.writeln(parser.usage);
    return 64;
  }

  if (args['help'] as bool) {
    stdout.writeln(_usageHeader);
    stdout.writeln(parser.usage);
    return 0;
  }

  final rootPath = (args['root'] as String?) ?? workingDirectory;
  final KarekiConfig config;
  try {
    config = KarekiConfig.load(rootPath);
  } on FormatException catch (error) {
    stderr.writeln('kareki: $error');
    return 64;
  }

  final formatName = args['format'] as String?;
  final format = formatName == null
      ? config.output
      : OutputFormat.values.byName(formatName);

  final packagesArg = (args['packages'] as List<String>?) ?? const [];
  final packages = packagesArg.isEmpty ? null : packagesArg.toSet();
  final rulesArg = (args['rule'] as List<String>?) ?? const [];
  final rules = rulesArg.isEmpty ? null : rulesArg.toSet();
  if (rules != null) {
    final unknown = rules.difference(RuleId.all);
    if (unknown.isNotEmpty) {
      stderr.writeln("kareki: unknown rule(s): ${unknown.join(', ')}");
      return 64;
    }
  }

  final request = RunRequest(
    rootPath: rootPath,
    config: config,
    includePackages: packages,
    enabledRules: rules,
    strictDependencies: args['strict'] as bool,
    sdkPath: switch (args['sdk-path'] as String?) {
      final path? => p.normalize(p.join(workingDirectory, path)),
      null => null,
    },
  );

  int report(RunResult result) =>
      _reportResult(result, args, rootPath, config, format);
  final code = await _analyzeAndReport(request, report);
  return code;
}

Future<int> _analyzeAndReport(
  RunRequest request,
  int Function(RunResult) report,
) async {
  try {
    return report(await KarekiRunner().analyze(request));
  } on ResolvedAnalysisException catch (error) {
    stderr.writeln('kareki: $error');
    return 2;
  }
}

int _reportResult(
  RunResult result,
  ArgResults args,
  String rootPath,
  KarekiConfig config,
  OutputFormat format,
) {
  for (final warning in result.analysisWarnings) {
    stderr.writeln('kareki: $warning');
  }

  for (final usage in result.localizationUsage) {
    stderr.writeln(
      'kareki: localization ${usage.packageName}: '
      '${usage.used} used, ${usage.unused} unused, ${usage.unknown} unknown '
      '(${p.relative(usage.templatePath, from: rootPath)}).',
    );
  }

  final baselineOverride = args['baseline'] as String?;
  final baselinePath = _resolveBaselinePath(
    rootPath: rootPath,
    configured: config.baselinePath,
    override: baselineOverride,
  );

  if (args['write-baseline'] as bool) {
    if (baselinePath == null) {
      stderr.writeln(
        'kareki: --write-baseline requires either --baseline <path> '
        'or `baseline:` in kareki-config.yaml.',
      );
      return 64;
    }
    if (result.localizationUsage.any((usage) => usage.unknown > 0)) {
      stderr.writeln(
        'kareki: cannot write baseline while localization keys have unknown usage; '
        'resolve the localization warnings first.',
      );
      return 2;
    }
    Baseline.write(baselinePath, result.findings, rootPath: rootPath);
    final rel = p.relative(baselinePath, from: rootPath);
    stderr.writeln(
      'kareki: wrote ${result.findings.length} finding(s) to $rel.',
    );
    return 0;
  }

  var findings = result.findings;
  var suppressed = 0;
  if (baselinePath != null) {
    final Baseline? baseline;
    try {
      baseline = Baseline.load(baselinePath);
    } on FormatException catch (e) {
      stderr.writeln('kareki: ${e.message}');
      return 64;
    }
    if (baseline != null) {
      final kept = <Finding>[];
      for (final f in findings) {
        if (baseline.contains(f, rootPath: rootPath)) {
          suppressed++;
        } else {
          kept.add(f);
        }
      }
      findings = kept;
    }
  }

  final reporter = _reporterFor(format);
  stdout.writeln(reporter.render(findings, rootPath: rootPath));

  if (format == OutputFormat.text) {
    final suppressedNote = suppressed > 0
        ? ' ($suppressed suppressed by baseline)'
        : '';
    stderr.writeln(
      'kareki: analyzed ${result.filesAnalyzed} file(s) across '
      '${result.packagesAnalyzed} package(s) in '
      '${result.elapsed.inMilliseconds}ms$suppressedNote.',
    );
  }

  return findings.isEmpty ? 0 : 1;
}

String? _resolveBaselinePath({
  required String rootPath,
  required String? configured,
  required String? override,
}) {
  final raw = override ?? configured;
  if (raw == null || raw.isEmpty) return null;
  return p.isAbsolute(raw) ? raw : p.normalize(p.join(rootPath, raw));
}

Reporter _reporterFor(OutputFormat format) {
  switch (format) {
    case OutputFormat.text:
      return TextReporter();
    case OutputFormat.json:
      return JsonReporter();
  }
}

const String _usageHeader = '''
kareki — multi-package dead code detector for Dart and Flutter monorepos.

Usage: kareki [options]
''';

ArgParser _buildArgParser() {
  return ArgParser()
    ..addOption(
      'sdk-path',
      help: 'Dart SDK root (required for native executables outside the SDK).',
    )
    ..addOption(
      'root',
      help: 'Workspace root directory (defaults to current directory).',
    )
    ..addOption(
      'format',
      abbr: 'f',
      help: 'Output format. Overrides kareki-config.yaml.',
      allowed: ['text', 'json'],
    )
    ..addMultiOption(
      'packages',
      help:
          'Report findings only for these package names (repeatable). '
          'References are still collected across the discovered workspace.',
    )
    ..addMultiOption(
      'rule',
      help:
          'Enable only these rule ids (repeatable). '
          'By default, runs all rules except test_only_public.',
    )
    ..addFlag(
      'strict',
      help:
          'Treat dev_dependencies the same as dependencies '
          'for unused_pub_dependency.',
      negatable: false,
    )
    ..addOption(
      'baseline',
      help:
          'Path to a baseline file. Findings present in the baseline '
          'are suppressed from output. Overrides `baseline:` in '
          'kareki-config.yaml.',
    )
    ..addFlag(
      'write-baseline',
      help:
          'Write the current findings to the baseline file and exit. '
          'Requires --baseline <path> or `baseline:` in config.',
      negatable: false,
    )
    ..addFlag(
      'help',
      abbr: 'h',
      help: 'Show this usage information.',
      negatable: false,
    );
}
