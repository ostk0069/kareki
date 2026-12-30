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

/// Copy an entire fixture or overlay. Generated package configuration is
/// always created for the new workspace, not copied from the repository.
bool copyFixtureDirectory(Directory source, Directory destination) {
  var copiedPubspec = false;
  for (final entity in source.listSync(followLinks: false)) {
    final name = p.basename(entity.path);
    if (name == '.dart_tool') continue;
    if (entity is Directory) {
      final child = Directory(p.join(destination.path, name))
        ..createSync(recursive: true);
      copiedPubspec = copyFixtureDirectory(entity, child) || copiedPubspec;
    } else if (entity is File) {
      entity.copySync(p.join(destination.path, name));
      if (name == 'pubspec.yaml') copiedPubspec = true;
    } else {
      throw ArgumentError('Unsupported fixture entry: ${entity.path}');
    }
  }
  return copiedPubspec;
}

String _inside(String root, String relative) {
  final candidate = p.normalize(p.join(root, relative));
  if (p.isAbsolute(relative) || !p.isWithin(root, candidate)) {
    throw ArgumentError.value(relative, 'relative', 'Outside fixture root');
  }
  return candidate;
}
