import 'dart:io';

import 'package:glob/glob.dart';
import 'package:kareki/src/assets/flutter_assets.dart';
import 'package:kareki/src/assets/non_dart_asset_usage.dart';
import 'package:kareki/src/config/kareki_config.dart';
import 'package:kareki/src/dependency/analysis_options_dependencies.dart';
import 'package:kareki/src/dependency/builder_dependencies.dart';
import 'package:kareki/src/dependency/native_plugin_dependencies.dart';
import 'package:kareki/src/dependency/pub_dependency_checker.dart';
import 'package:kareki/src/entry_points/entry_point_resolver.dart';
import 'package:kareki/src/generated/flutter_localizations.dart';
import 'package:kareki/src/l10n/flutter_l10n.dart';
import 'package:kareki/src/model/declaration.dart';
import 'package:kareki/src/model/finding.dart';
import 'package:kareki/src/model/localization_usage.dart';
import 'package:kareki/src/model/package_info.dart';
import 'package:kareki/src/parser/declaration_collector.dart';
import 'package:kareki/src/preset/preset_registry.dart';
import 'package:kareki/src/reachability/analysis_work.dart';
import 'package:kareki/src/reachability/resolved_reachability.dart';
import 'package:kareki/src/reachability/unused_file_detector.dart';
import 'package:kareki/src/workspace/dart_source_files.dart';
import 'package:kareki/src/workspace/workspace_loader.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

class _AnalysisInput {
  _AnalysisInput(
    this.packages,
    this.parsedFiles,
    this.generatedPaths,
    this.packageRoots,
    this.entryPoints,
    this.localizations,
    this.assets,
    this.nonDartAssetUses,
  );

  final List<PackageInfo> packages;
  final List<ParsedFile> parsedFiles;
  final Set<String> generatedPaths;
  final Map<String, String> packageRoots;
  final EntryPointSet entryPoints;
  final List<FlutterL10n> localizations;
  final List<FlutterAsset> assets;
  final Set<String> nonDartAssetUses;
}

/// Configurable input for [KarekiRunner.run].
class RunRequest {
  /// Creates a run request. [rootPath] is the absolute path of the
  /// workspace root (the directory holding `kareki-config.yaml`,
  /// `melos.yaml`, and/or root `pubspec.yaml`).
  RunRequest({
    required this.rootPath,
    required this.config,
    this.includePackages,
    this.enabledRules,
    this.strictDependencies = false,
    this.disregardFileLevelIgnores = false,
    this.disregardParameterNameExcludes = false,
    this.disregardNameExcludes = false,
    this.sdkPath,
  });

  /// Workspace root used for package discovery, glob matching, and
  /// relative-path reporting.
  final String rootPath;

  /// Parsed `kareki-config.yaml`, or [KarekiConfig.defaults] for
  /// out-of-the-box behaviour.
  final KarekiConfig config;

  /// Report findings only for these package names. `null` reports all packages
  /// not ignored by configuration. References are still collected across the
  /// discovered workspace.
  final Set<String>? includePackages;

  /// Optional override selecting rules to run. `null` uses the default rules.
  /// `KarekiConfig.ignoreRules` applies to either selection.
  final Set<String>? enabledRules;

  /// When `true`, `unused_pub_dependency` also flags entries under
  /// `dev_dependencies:` (default: `false`).
  final bool strictDependencies;

  /// When `true`, `// kareki: ignore_for_file=...` directives are
  /// **not** applied — findings normally suppressed by the directive
  /// are emitted as if it were absent. Used by `kareki doctor` to
  /// figure out which directives actually suppress something and which
  /// are dead.
  final bool disregardFileLevelIgnores;

  /// When `true`, `exclude.parameter_names` is not applied. Used by
  /// `kareki doctor` to identify entries that suppress no current finding.
  final bool disregardParameterNameExcludes;

  /// Evaluate findings hidden by exclude.names for doctor.
  final bool disregardNameExcludes;

  /// Optional Dart SDK root. Useful when running a native executable.
  final String? sdkPath;
}

/// Result of one analysis run.
class RunResult {
  /// Creates a run result. Produced by [KarekiRunner.run]; user code
  /// usually only consumes instances.
  RunResult({
    required this.findings,
    required this.packagesAnalyzed,
    required this.filesAnalyzed,
    required this.elapsed,
    this.analysisWarnings = const [],
    this.localizationUsage = const [],
  });

  /// All detections produced by the run, in deterministic order
  /// suitable for direct rendering or baseline diffs.
  final List<Finding> findings;

  /// Number of workspace packages included in reports (after applying
  /// `ignore.packages` and `--packages` filters).
  final int packagesAnalyzed;

  /// Number of non-generated `.dart` files contributing to the
  /// reachability index.
  final int filesAnalyzed;

  /// Wall-clock duration of the run.
  final Duration elapsed;

  /// Conservative approximations made by the resolved engine.
  final List<String> analysisWarnings;

  /// Localization reference evidence, independent of report suppressions.
  final List<LocalizationUsage> localizationUsage;
}

/// Orchestrates workspace discovery, parsing, entry-point resolution,
/// reachability BFS, and rule evaluation.
///
/// Stateless — instantiate once and call [run] for each analysis.
class KarekiRunner {
  /// Executes a single analysis described by [request] and returns the
  /// collected findings.
  Future<RunResult> run(RunRequest request) => analyze(request);

  /// Resolves declaration identities before evaluating rules.
  Future<RunResult> analyze(RunRequest request) async =>
      (await analyzeVariants([request])).single;

  /// Evaluate reporting variants against one immutable source snapshot.
  ///
  /// Requests must share the same root, configuration instance, and package
  /// filter instance. Only rules and suppression/reporting flags may differ.
  /// Resolution is performed once with the union of required capabilities;
  /// no analyzer state survives the call or is reused across invocations.
  Future<List<RunResult>> analyzeVariants(List<RunRequest> requests) async {
    if (requests.isEmpty) return [];
    final request = requests.first;
    if (requests.any(
      (other) =>
          other.rootPath != request.rootPath ||
          other.sdkPath != request.sdkPath ||
          !identical(other.config, request.config) ||
          !identical(other.includePackages, request.includePackages),
    )) {
      throw ArgumentError('Analysis variants must share their source scope.');
    }
    final stopwatch = Stopwatch()..start();
    final trackL10n = requests.any(
      (variant) => _ruleEnabled(RuleId.unusedL10n, variant),
    );
    final trackUnusedAssets = requests.any(
      (variant) => _ruleEnabled(RuleId.unusedAsset, variant),
    );
    final input = _prepare(
      request,
      trackL10n: trackL10n,
      trackUnusedAssets: trackUnusedAssets,
    );
    final trackAssets = requests.any(
      (variant) => _ruleEnabled(RuleId.unusedPubDependency, variant),
    );
    final trackTestOnlyPublic = requests.any(
      (variant) => _ruleEnabled(RuleId.testOnlyPublic, variant),
    );
    final needsGraph =
        trackTestOnlyPublic ||
        requests.any(
          (variant) =>
              _ruleEnabled(RuleId.unusedElement, variant) ||
              _ruleEnabled(RuleId.testOnlyUsed, variant) ||
              _ruleEnabled(RuleId.unusedParameterOptional, variant),
        );
    // Flutter font assets require resolved SDK constants even in a dependency-
    // only run. Pure Dart dependency checks retain their syntax-only fast path.
    final needsAssets =
        trackAssets &&
        input.packages.any(
          (package) => package.dependencies.contains('flutter'),
        );
    final resolved =
        needsGraph ||
            input.assets.isNotEmpty ||
            needsAssets ||
            (trackL10n &&
                input.localizations.any(
                  (family) =>
                      family.keys.isNotEmpty ||
                      File(family.outputPath).existsSync(),
                ))
        ? await ResolvedReachability.build(
            files: input.parsedFiles,
            generatedPaths: input.generatedPaths,
            entryPoints: input.entryPoints,
            config: request.config,
            packageRoots: input.packageRoots,
            trackAssets: trackAssets,
            trackTestOnlyPublic: trackTestOnlyPublic,
            localizations: input.localizations,
            assets: input.assets,
            sdkPath: request.sdkPath,
            trackArguments: requests.any(
              (variant) =>
                  _ruleEnabled(RuleId.unusedParameterOptional, variant),
            ),
          )
        : null;
    return [
      for (final variant in requests)
        _evaluate(variant, input, stopwatch, resolved: resolved),
    ];
  }

  _AnalysisInput _prepare(
    RunRequest request, {
    required bool trackL10n,
    required bool trackUnusedAssets,
  }) {
    recordAnalysisWork(AnalysisWork.prepareWorkspace);
    final workspaceLoader = WorkspaceLoader(rootPath: request.rootPath);
    final allPackages = workspaceLoader.load(
      include: request.config.includePackages,
      exclude: request.config.excludePackages,
    );

    final packages = allPackages.where((pkg) {
      if (request.config.ignorePackages.contains(pkg.name)) return false;
      if (request.includePackages != null &&
          !request.includePackages!.contains(pkg.name)) {
        return false;
      }
      return true;
    }).toList();

    final excludeGlobs = request.config.excludeFiles
        .map((pattern) => Glob(pattern, recursive: true))
        .toList();

    final collector = DeclarationCollector();
    final parsedFiles = <ParsedFile>[];
    final generatedPaths = <String>{};
    final localizations = <FlutterL10n>[];
    final assets = <FlutterAsset>[];

    // Reporting filters never remove reference sources.
    final sourcePackages = [...allPackages];
    // A nested workspace package (for example, example/) owns its files.
    // Collect it first so the parent's recursive walk cannot create a
    // second set of declaration records with a different package owner.
    sourcePackages.sort(
      (a, b) => b.rootPath.length.compareTo(a.rootPath.length),
    );
    final collectedPaths = <String>{};
    for (final pkg in sourcePackages) {
      final Set<String> localizationOutputs;
      try {
        localizationOutputs = flutterLocalizationOutputs(pkg.rootPath);
        if (trackL10n) {
          final family = FlutterL10n.load(
            pkg.rootPath,
            pkg.name,
            localizationOutputs,
          );
          if (family != null) localizations.add(family);
        }
      } on YamlException catch (error) {
        throw ResolvedAnalysisException([
          'Cannot read Flutter localization configuration in ${pkg.rootPath}: $error',
        ]);
      } on FormatException catch (error) {
        throw ResolvedAnalysisException([
          'Cannot read Flutter localization inputs in ${pkg.rootPath}: $error',
        ]);
      } on FileSystemException catch (error) {
        throw ResolvedAnalysisException([
          'Cannot read Flutter localization inputs in ${pkg.rootPath}: $error',
        ]);
      }
      if (trackUnusedAssets) {
        try {
          assets.addAll(FlutterAsset.load(pkg.rootPath, pkg.name));
        } on Object catch (error) {
          throw ResolvedAnalysisException([
            'Cannot read Flutter assets in ${pkg.rootPath}: $error',
          ]);
        }
      }
      // Configured gen-l10n outputs may live outside the ordinary Dart source
      // directories. Resolve those exact files too, never an entire directory.
      final configuredOutputs = localizationOutputs
          .map(File.new)
          .where((file) => file.existsSync())
          .toList();
      configuredOutputs.addAll(
        {
          for (final asset in assets)
            if (asset.packageName == pkg.name && asset.color != null)
              asset.color!.outputPath,
        }.map(File.new).where((file) => file.existsSync()),
      );
      generatedPaths.addAll(configuredOutputs.map((file) => file.path));
      for (final file in [
        ...packageDartFiles(pkg.rootPath),
        ...configuredOutputs,
      ]) {
        final relForGlob = p.relative(file.path, from: request.rootPath);
        final excluded = excludeGlobs.any(
          (g) => g.matches(relForGlob) || g.matches(p.basename(file.path)),
        );
        ParsedFile? parsed;
        try {
          if (!collectedPaths.add(file.resolveSymbolicLinksSync())) {
            continue;
          }
          parsed = collector.collect(
            path: file.path,
            packageName: pkg.name,
            content: file.readAsStringSync(),
          );
        } on Object catch (error) {
          throw ResolvedAnalysisException([
            'Cannot parse ${file.path}: $error',
          ]);
        }
        parsedFiles.add(parsed);
        if (excluded ||
            parsed.isGeneratedByHeader ||
            localizationOutputs.contains(p.normalize(file.path))) {
          generatedPaths.add(file.path);
        }
      }
    }

    final presetRegistry = PresetRegistry(
      enabledPresetNames: request.config.enabledPresetNames,
      customPresets: request.config.customPresets,
    );

    final entryResolver = EntryPointResolver(
      config: request.config,
      presetRegistry: presetRegistry,
    );
    final packageRoots = <String, String>{
      for (final pkg in sourcePackages) pkg.name: pkg.rootPath,
    };
    final entryPoints = entryResolver.resolve(
      files: parsedFiles,
      // Treat every excluded file as "generated" for keep-alive purposes:
      // its internal identifier references seed the reachability root set,
      // so symbols only used by excluded code (e.g. base classes inherited
      // by *.fake.dart) are not falsely reported as unused.
      generatedFilePaths: generatedPaths,
      additionalKeepAlivePaths: generatedPaths,
      rootPath: request.rootPath,
      packageRoots: packageRoots,
    );

    final Set<String> nonDartAssetUses;
    try {
      nonDartAssetUses = NonDartAssetUsage.collect(request.rootPath, assets);
    } on Object catch (error) {
      throw ResolvedAnalysisException([
        'Cannot read asset consumer sources: $error',
      ]);
    }
    return _AnalysisInput(
      packages,
      parsedFiles,
      generatedPaths,
      packageRoots,
      entryPoints,
      localizations,
      assets,
      nonDartAssetUses,
    );
  }

  RunResult _evaluate(
    RunRequest request,
    _AnalysisInput input,
    Stopwatch stopwatch, {
    ResolvedReachability? resolved,
  }) {
    final packages = input.packages;
    final parsedFiles = input.parsedFiles;
    final generatedPaths = input.generatedPaths;
    final packageRoots = input.packageRoots;
    final entryPoints = input.entryPoints;
    final presetRegistry = PresetRegistry(
      enabledPresetNames: request.config.enabledPresetNames,
      customPresets: request.config.customPresets,
    );

    final declarationFiles = parsedFiles
        .where((f) => !generatedPaths.contains(f.path))
        .toList();
    final declarations = declarationFiles.expand((f) => f.declarations);
    final enclosingTypes = {
      for (final declaration in declarations)
        if (declaration.enclosingTypeName == null)
          (declaration.packageName, declaration.libraryPath, declaration.name):
              declaration,
    };
    // BFS from all entry points (production ∪ test). Used by
    // `unused_element` — anything reachable from any entry point is
    // alive.
    final reachable = resolved?.reachable ?? const <DeclarationRecord>{};
    // BFS from production entry points only. A declaration reachable
    // from `reachable` but not from `productionReachable` is consumed
    // only by tests (`test_only_used`).
    //
    // Filter out declarations in test source so that production roots
    // sharing a simple name with a test declaration (e.g. `main`
    // declared in both `bin/main.dart` and `test/foo_test.dart`)
    // don't transitively pull in test-only symbols via the test
    // declaration's outgoing edges.
    bool isRecordInTestSource(DeclarationRecord record) {
      final pkgRoot = packageRoots[record.packageName];
      if (pkgRoot == null) return false;
      return isTestSourcePath(record.libraryPath, packageRoot: pkgRoot);
    }

    final productionReachable =
        resolved?.productionReachable ?? const <DeclarationRecord>{};

    final fileIgnores = <String, Set<String>>{
      for (final file in declarationFiles) file.path: file.fileLevelIgnores,
    };
    final lineIgnores = <String, Map<int, Set<String>>>{
      for (final file in declarationFiles) file.path: file.lineLevelIgnores,
    };

    // Returns `true` when the finding at (path, line) is silenced by a
    // `// kareki: ignore=<rule|name>` directive matching either the
    // rule id or the declaration/parameter simple name. Disabled along
    // with file-level directives under `disregardFileLevelIgnores` so
    // `kareki doctor` can detect stale per-line directives the same way
    // it does for `ignore_for_file`.
    bool isLineIgnored(String path, int line, String ruleId, String? name) {
      if (request.disregardFileLevelIgnores) return false;
      final byLine = lineIgnores[path];
      if (byLine == null) return false;
      final set = byLine[line];
      if (set == null) return false;
      if (set.contains(ruleId)) return true;
      if (name != null && set.contains(name)) return true;
      return false;
    }

    final findings = <Finding>[];

    final unusedElementEnabled = _ruleEnabled(RuleId.unusedElement, request);
    final testOnlyUsedEnabled = _ruleEnabled(RuleId.testOnlyUsed, request);
    final testOnlyPublic = _ruleEnabled(RuleId.testOnlyPublic, request)
        ? resolved?.testOnlyPublic ?? const <DeclarationRecord>{}
        : const <DeclarationRecord>{};

    if (unusedElementEnabled ||
        testOnlyUsedEnabled ||
        testOnlyPublic.isNotEmpty) {
      for (final declaration in declarations) {
        // Preserve the reporting policy for operators. Their resolved edges
        // still retain dependencies, but operators themselves are not findings.
        if (_isOperatorName(declaration.name)) continue;
        final enclosingTypeName = declaration.enclosingTypeName;
        // An unnamed private constructor shares its source name with the type;
        // report the type rather than a second finding on the same name.
        if (!declaration.isLibraryPublic &&
            declaration.kind == DeclarationKind.constructor &&
            declaration.name == enclosingTypeName) {
          continue;
        }
        if (!request.disregardNameExcludes &&
            request.config.excludeNames.contains(declaration.name)) {
          continue;
        }
        if (declaration.annotations.any(
          entryPoints.keepAliveAnnotations.contains,
        )) {
          continue;
        }

        final ignores = request.disregardFileLevelIgnores
            ? const <String>{}
            : (fileIgnores[declaration.libraryPath] ?? const {});
        final isReachable = reachable.contains(declaration);
        final isProductionReachable = productionReachable.contains(declaration);

        // `@override` declarations are framework / supertype contract
        // implementations: invoked via dynamic dispatch whenever the
        // enclosing type is reachable (e.g. `CustomPainter.shouldRepaint`,
        // `Widget.build`). Keep the conservative reporting exemption for a
        // reachable host in addition to the graph's resolved override edges.
        var hasReachableOverrideHost = false;
        var hasProductionReachableOverrideHost = false;
        if (declaration.annotations.contains('override') &&
            enclosingTypeName != null) {
          final enclosing =
              enclosingTypes[(
                declaration.packageName,
                declaration.libraryPath,
                enclosingTypeName,
              )];
          if (enclosing != null) {
            if (reachable.contains(enclosing)) {
              hasReachableOverrideHost = true;
            }
            if (productionReachable.contains(enclosing)) {
              hasProductionReachableOverrideHost = true;
            }
          }
        }

        if (unusedElementEnabled && !isReachable && !hasReachableOverrideHost) {
          if (!ignores.contains(RuleId.unusedElement) &&
              !ignores.contains(declaration.name) &&
              !isLineIgnored(
                declaration.libraryPath,
                declaration.line,
                RuleId.unusedElement,
                declaration.name,
              )) {
            findings.add(
              Finding(
                ruleId: RuleId.unusedElement,
                severity: Severity.warning,
                message: _messageFor(declaration),
                packageName: declaration.packageName,
                filePath: declaration.libraryPath,
                line: declaration.line,
                column: declaration.column,
                length: declaration.length,
                stableId: declaration.stableId,
              ),
            );
          }
          continue;
        }

        // test_only_used: declaration is reachable, but not from
        // production. Only meaningful when the declaration itself
        // lives in production source — flagging test helpers
        // (declared in `test/`) just because they're not used in
        // production would be noise. `@override` members of
        // production-reachable types are excluded for the same
        // reason as for `unused_element`: virtual dispatch from
        // production code never appears as a SimpleIdentifier and
        // would otherwise yield false positives.
        if (testOnlyUsedEnabled &&
            declaration.isLibraryPublic &&
            isReachable &&
            !isProductionReachable &&
            !hasProductionReachableOverrideHost &&
            !isRecordInTestSource(declaration)) {
          if (ignores.contains(RuleId.testOnlyUsed) ||
              ignores.contains(declaration.name)) {
            continue;
          }
          if (isLineIgnored(
            declaration.libraryPath,
            declaration.line,
            RuleId.testOnlyUsed,
            declaration.name,
          )) {
            continue;
          }
          findings.add(
            Finding(
              ruleId: RuleId.testOnlyUsed,
              severity: Severity.warning,
              message: _testOnlyMessageFor(declaration),
              packageName: declaration.packageName,
              filePath: declaration.libraryPath,
              line: declaration.line,
              column: declaration.column,
              length: declaration.length,
              stableId: declaration.stableId,
            ),
          );
        }
        if (testOnlyPublic.contains(declaration) &&
            !ignores.contains(RuleId.testOnlyPublic) &&
            !ignores.contains(declaration.name) &&
            !isLineIgnored(
              declaration.libraryPath,
              declaration.line,
              RuleId.testOnlyPublic,
              declaration.name,
            )) {
          findings.add(
            Finding(
              ruleId: RuleId.testOnlyPublic,
              severity: Severity.warning,
              message:
                  "Function '${declaration.name}' is only referenced by its "
                  'own library and tests. Consider @visibleForTesting or '
                  'making it private and testing through the public API.',
              packageName: declaration.packageName,
              filePath: declaration.libraryPath,
              line: declaration.line,
              column: declaration.column,
              length: declaration.length,
              stableId: declaration.stableId,
            ),
          );
        }
      }
    }

    if (_ruleEnabled(RuleId.unusedParameter, request)) {
      for (final file in declarationFiles) {
        final ignores = request.disregardFileLevelIgnores
            ? const <String>{}
            : file.fileLevelIgnores;
        if (ignores.contains(RuleId.unusedParameter)) continue;
        for (final declaration in file.declarations) {
          if (declaration.unusedParameters.isEmpty) continue;
          // A declaration kept alive by a codegen annotation has a
          // signature dictated by the framework — flagging its params
          // would be noise.
          if (declaration.annotations.any(
            entryPoints.keepAliveAnnotations.contains,
          )) {
            continue;
          }
          for (final param in declaration.unusedParameters) {
            if (!request.disregardParameterNameExcludes &&
                request.config.excludeParameterNames.contains(param.name)) {
              continue;
            }
            if (ignores.contains(param.name)) continue;
            if (isLineIgnored(
              declaration.libraryPath,
              param.line,
              RuleId.unusedParameter,
              param.name,
            )) {
              continue;
            }
            findings.add(
              Finding(
                ruleId: RuleId.unusedParameter,
                severity: Severity.warning,
                message: _unusedParameterMessageFor(declaration, param),
                packageName: declaration.packageName,
                filePath: declaration.libraryPath,
                line: param.line,
                column: param.column,
                length: param.length,
                stableId: '${declaration.stableId}|param:${param.name}',
              ),
            );
          }
        }
      }
    }

    if (_ruleEnabled(RuleId.unusedParameterOptional, request)) {
      for (final file in declarationFiles) {
        final ignores = request.disregardFileLevelIgnores
            ? const <String>{}
            : file.fileLevelIgnores;
        if (ignores.contains(RuleId.unusedParameterOptional)) continue;
        for (final declaration in file.declarations) {
          if (declaration.optionalParameters.isEmpty) continue;
          if (declaration.annotations.any(
            entryPoints.keepAliveAnnotations.contains,
          )) {
            continue;
          }
          // Skip "public" members of library-private types — they can
          // only be reached from inside the library and are already
          // covered (and more precisely so) by Dart analyzer's own
          // hints.
          final enclosing = declaration.enclosingTypeName;
          if (enclosing != null && enclosing.startsWith('_')) continue;

          for (final param in declaration.optionalParameters) {
            // Only a per-parameter non-use proof permits a resolved finding.
            // Known usage wins over an unknown path; missing evidence does not.
            if (resolved!.optionalArgumentStates[param] !=
                OptionalArgumentState.unused) {
              continue;
            }
            if (!request.disregardParameterNameExcludes &&
                request.config.excludeParameterNames.contains(param.name)) {
              continue;
            }
            if (ignores.contains(param.name)) continue;
            if (isLineIgnored(
              declaration.libraryPath,
              param.line,
              RuleId.unusedParameterOptional,
              param.name,
            )) {
              continue;
            }
            findings.add(
              Finding(
                ruleId: RuleId.unusedParameterOptional,
                severity: Severity.warning,
                message: _unusedOptionalParameterMessageFor(declaration, param),
                packageName: declaration.packageName,
                filePath: declaration.libraryPath,
                line: param.line,
                column: param.column,
                length: param.length,
                stableId: '${declaration.stableId}|optparam:${param.name}',
              ),
            );
          }
        }
      }
    }

    if (_ruleEnabled(RuleId.unusedFile, request)) {
      // Pass all parsed files (including generated) so that imports from
      // generated code count as references. Generated files themselves are
      // present in entryPointPaths and therefore never reported.
      findings.addAll(
        UnusedFileDetector().detect(
          packages: packages,
          files: parsedFiles,
          entryPointPaths: entryPoints.entryPointPaths,
        ),
      );
    }

    if (_ruleEnabled(RuleId.unusedPubDependency, request)) {
      final filesByPackage = <String, List<ParsedFile>>{};
      for (final file in parsedFiles) {
        filesByPackage.putIfAbsent(file.packageName, () => []).add(file);
      }
      // Merge preset-derived mappings with top-level
      // `annotation_implied_packages` from config so both contribute.
      final annotationImpliedPackages = {
        ...presetRegistry.annotationImpliedPackages,
      };
      request.config.annotationImpliedPackages.forEach((annotation, packages) {
        annotationImpliedPackages
            .putIfAbsent(annotation, () => <String>{})
            .addAll(packages);
      });

      final nativePlugins = NativePluginDependencies();
      for (final pkg in packages) {
        findings.addAll(
          PubDependencyChecker().check(
            package: pkg,
            filesInPackage: filesByPackage[pkg.name] ?? const [],
            ignoredDeps:
                request.config.ignoredDependencies[pkg.name] ?? const {},
            annotationImpliedPackages: annotationImpliedPackages,
            sdkPackages: request.config.sdkPackages,
            strict: request.strictDependencies,
            nativePluginDependencies: nativePlugins.forPackage(
              pkg,
              strict: request.strictDependencies,
            ),
            configurationDependencies: {
              ...AnalysisOptionsDependencies().forPackage(
                pkg,
                filesByPackage[pkg.name] ?? const [],
              ),
              ...BuilderDependencies().forPackage(pkg),
            },
            assetDependencies:
                resolved?.assetDependencies[pkg.name] ?? const {},
          ),
        );
      }
    }

    if (_ruleEnabled(RuleId.unusedL10n, request)) {
      final globs = request.config.excludeFiles.map(
        (pattern) => Glob(pattern, recursive: true),
      );
      for (final family in input.localizations) {
        final relative = p.relative(
          family.templatePath,
          from: request.rootPath,
        );
        if (globs.any(
          (glob) =>
              glob.matches(relative) ||
              glob.matches(p.basename(family.templatePath)),
        )) {
          continue;
        }
        for (final key in family.keys.values) {
          if ((!request.disregardNameExcludes &&
                  request.config.excludeNames.contains(key.name)) ||
              (resolved?.l10nUses[family]?.contains(key.name) ?? false) ||
              (resolved?.l10nUnknown[family]?.contains(key.name) ?? false)) {
            continue;
          }
          findings.add(
            Finding(
              ruleId: RuleId.unusedL10n,
              severity: Severity.warning,
              message:
                  "Unused localization key '${key.name}' (${family.className}).",
              packageName: family.packageName,
              filePath: family.templatePath,
              line: key.line,
              column: key.column,
              length: key.length,
              stableId:
                  '${family.packageName}|${family.templatePath}|l10n:${key.name}',
            ),
          );
        }
      }
    }

    if (_ruleEnabled(RuleId.unusedAsset, request)) {
      final globs = request.config.excludeFiles
          .map((pattern) => Glob(pattern, recursive: true))
          .toList();
      for (final asset in input.assets) {
        if (input.nonDartAssetUses.contains(asset.id) ||
            (resolved?.usedAssets.contains(asset.id) ?? false)) {
          continue;
        }
        if (!request.disregardNameExcludes &&
            request.config.excludeNames.contains(asset.name)) {
          continue;
        }
        final root = input.packageRoots[asset.packageName]!;
        final relative = p.relative(
          asset.definitionPath,
          from: request.rootPath,
        );
        final assetRelative = p.relative(
          p.join(root, asset.name),
          from: request.rootPath,
        );
        if (globs.any(
          (glob) =>
              glob.matches(relative) ||
              glob.matches(p.basename(asset.definitionPath)) ||
              (!asset.font &&
                  asset.color == null &&
                  (glob.matches(assetRelative) ||
                      glob.matches(p.basename(asset.name)))),
        )) {
          continue;
        }
        findings.add(
          Finding(
            ruleId: RuleId.unusedAsset,
            severity: Severity.warning,
            message:
                "Unused ${asset.font ? 'font family' : asset.kind} '${asset.name}'.",
            packageName: asset.packageName,
            filePath: asset.definitionPath,
            line: asset.line,
            column: asset.column,
            length: asset.length,
            stableId:
                '${asset.packageName}|${asset.definitionPath}|${asset.kind}:${asset.name}',
          ),
        );
      }
    }

    final reportingPackages = packages.map((p) => p.name).toSet();
    findings.removeWhere((f) => !reportingPackages.contains(f.packageName));
    stopwatch.stop();
    return RunResult(
      findings: findings,
      packagesAnalyzed: packages.length,
      filesAnalyzed: declarationFiles
          .where((f) => reportingPackages.contains(f.packageName))
          .length,
      elapsed: stopwatch.elapsed,
      analysisWarnings: resolved?.warnings ?? const [],
      localizationUsage: _ruleEnabled(RuleId.unusedL10n, request)
          ? (resolved?.localizationUsage ?? const [])
                .where((usage) => reportingPackages.contains(usage.packageName))
                .toList()
          : const [],
    );
  }

  bool _ruleEnabled(String rule, RunRequest request) {
    if (request.config.ignoreRules.contains(rule)) return false;
    return request.enabledRules?.contains(rule) ??
        rule != RuleId.testOnlyPublic;
  }

  bool _isOperatorName(String name) {
    if (name.isEmpty) return false;
    final first = name.codeUnitAt(0);
    // Identifiers start with a letter or underscore. Operators start with
    // any other character: `<`, `>`, `=`, `[`, `+`, `-`, `*`, `/`, `~`,
    // `&`, `|`, `^`, `%`, `!`.
    final isLetter =
        (first >= 0x41 && first <= 0x5A) ||
        (first >= 0x61 && first <= 0x7A) ||
        first == 0x5F;
    return !isLetter;
  }

  String _messageFor(DeclarationRecord declaration) {
    final qualifier = declaration.enclosingTypeName != null
        ? '${declaration.enclosingTypeName}.${declaration.name}'
        : declaration.name;
    final kind = declaration.kind == DeclarationKind.enumConstant
        ? 'enum value'
        : declaration.kind.name;
    final visibility = declaration.isLibraryPublic ? 'public' : 'private';
    return "Unused $visibility $kind '$qualifier'.";
  }

  String _unusedParameterMessageFor(
    DeclarationRecord declaration,
    ParameterRecord parameter,
  ) {
    final qualifier = declaration.enclosingTypeName != null
        ? '${declaration.enclosingTypeName}.${declaration.name}'
        : declaration.name;
    return "Parameter '${parameter.name}' of '$qualifier' is never used.";
  }

  String _unusedOptionalParameterMessageFor(
    DeclarationRecord declaration,
    OptionalParameterRecord parameter,
  ) {
    final enclosing = declaration.enclosingTypeName;
    // Unnamed constructors are recorded under the class's simple name
    // (so `Foo(...)` call sites can be matched), which would otherwise
    // render the qualifier as `Foo.Foo` — collapse it to just `Foo()`.
    final qualifier = enclosing == null
        ? declaration.name
        : enclosing == declaration.name &&
              declaration.kind == DeclarationKind.constructor
        ? '$enclosing()'
        : '$enclosing.${declaration.name}';
    return "Optional parameter '${parameter.name}' of '$qualifier' is "
        'never passed at any call site.';
  }

  String _testOnlyMessageFor(DeclarationRecord declaration) {
    final qualifier = declaration.enclosingTypeName != null
        ? '${declaration.enclosingTypeName}.${declaration.name}'
        : declaration.name;
    final kind = declaration.kind == DeclarationKind.enumConstant
        ? 'enum value'
        : declaration.kind.name;
    return "Public $kind '$qualifier' is only "
        'referenced from test code.';
  }
}
