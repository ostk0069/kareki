import 'dart:io';

import 'package:path/path.dart' as p;

/// Checked-in fixture data is never changed by tests. A case contains a
/// workspace and may contain named variants that overlay files in it.
Directory fixtureDirectory(String caseId, {String? variant}) {
  final fixtures = p.join(Directory.current.path, 'test_fixtures');
  final casePath = _inside(fixtures, caseId);
  final source = Directory(
    variant == null
        ? p.join(casePath, 'workspace')
        : _inside(p.join(casePath, 'variants'), variant),
  );
  if (!source.existsSync()) {
    throw ArgumentError('Missing test fixture: ${source.path}');
  }
  return source;
}

/// Copy only the selected source file, preserving its original bytes.
void copyFixtureFile(
  Directory source,
  String relativePath,
  Directory destination,
) {
  final input = File(_inside(source.path, relativePath));
  final output = File(_inside(destination.path, relativePath));
  output.parent.createSync(recursive: true);
  input.copySync(output.path);
}

/// Copy an entire fixture or overlay. Generated package configuration is
/// always created for the new workspace, not copied from the repository.
void copyFixtureDirectory(Directory source, Directory destination) {
  for (final entity in source.listSync(followLinks: false)) {
    final name = p.basename(entity.path);
    if (name == '.dart_tool') continue;
    if (entity is Directory) {
      final child = Directory(p.join(destination.path, name))
        ..createSync(recursive: true);
      copyFixtureDirectory(entity, child);
    } else if (entity is File) {
      entity.copySync(p.join(destination.path, name));
    } else {
      throw ArgumentError('Unsupported fixture entry: ${entity.path}');
    }
  }
}

String _inside(String root, String relative) {
  final candidate = p.normalize(p.join(root, relative));
  if (p.isAbsolute(relative) || !p.isWithin(root, candidate)) {
    throw ArgumentError.value(relative, 'relative', 'Outside fixture root');
  }
  return candidate;
}
