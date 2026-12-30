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
- For existing suites with shared setup, apply **one case directory** with
  `workspace.applyFixture(caseId)`. Do not copy individual fixture files.
  Tests that deliberately change the workspace during analysis apply one named
  overlay with `workspace.applyFixture(caseId, variant: '...')` at the point
  of the change. Older sequential cases use `step_02` or `edit_2`; give new
  variants semantic names. Shared setup and external workspaces have separate
  case paths. If a fixture contains a pubspec, package configuration is rebuilt
  once after the entire overlay is copied.
- Use complete workspaces via `fromFixture` for new, self-contained tests and
  static suite setup. The temporary workspace is an isolation boundary, not a
  separate fixture for every source file or a second test framework.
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
