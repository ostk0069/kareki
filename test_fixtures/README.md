# Test fixtures

Fixtures are **inputs to Kareki**, not source code of Kareki itself and not
tests executed by package:test. Some are intentionally invalid, unformatted,
or contain dead declarations. Do not run the formatter or analyzer over them.

The directories mirror the test suite and the behavior being verified:

```
runner/reachability/abstract_getter/super_dispatch/
  workspace/
    pubspec.yaml
    lib/api.dart
    bin/main.dart
  variants/
    explicit_this/
      bin/main.dart
```

- For a self-contained analysis case, use
  `TestWorkspace.fromFixture('runner/reachability/abstract_getter/super_dispatch')`
  (optionally pass `variant: 'explicit_this'`). Dispose of the workspace with
  `addTearDown(workspace.dispose)`. The files are copied into a fresh temp
  directory, the overlay applied, and package configuration generated once.
- For tests that build a workspace dynamically or deliberately change files
  during analysis, use `workspace.copyFixture(caseId, relativePath)` (or the
  same method with the named variant). Shared setup is in the suite's
  `setup` case; the test still chooses *when* to copy or overwrite files.
  Some migrated sequential edits have names like `edit_2`; use semantic names
  for new variants. Separate external workspaces have their own case paths.
- Keep expectations in the corresponding `*_test.dart` test, not in fixture
  code. Assert both positive and negative findings. Use the real Kareki runner.
- Keep generated input and genuinely parameterized source strings inline where
  they express the test's variable data. Static Dart source belongs here.
- Never generate or check in a fixture's `.dart_tool` directory. Do not edit the
  original fixture during a test. Never normalize whitespace or trailing
  newlines when migrating existing source, since findings include positions.

The legacy `test/fixtures` workspaces use the same read-only copy pattern;
the pinned external l10n consumer package remains there so its lockfile and
CI bootstrap path are unchanged.
