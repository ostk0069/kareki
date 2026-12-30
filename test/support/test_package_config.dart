import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Bootstrap synthetic test packages without fetching their deliberately fake
/// dependency declarations. Imports resolve to real installed test dependencies
/// or to the explicitly scaffolded local packages, never to production stubs.
void configureTestPackages(String root, {String languageVersion = '3.10'}) {
  final ownConfig = File(
    p.join(Directory.current.path, '.dart_tool', 'package_config.json'),
  );
  final entries = <String, Map<String, Object?>>{};
  final installed =
      jsonDecode(ownConfig.readAsStringSync()) as Map<String, dynamic>;
  for (final entry
      in (installed['packages'] as List).cast<Map<String, dynamic>>()) {
    entries[entry['name'] as String] = {
      ...entry,
      'rootUri': ownConfig.uri.resolve(entry['rootUri'] as String).toString(),
    };
  }
  for (final file in Directory(
    root,
  ).listSync(recursive: true).whereType<File>()) {
    if (p.basename(file.path) != 'pubspec.yaml') continue;
    final name = RegExp(
      r'^name:\s*(\S+)',
      multiLine: true,
    ).firstMatch(file.readAsStringSync())?.group(1);
    if (name == null) continue;
    entries[name] = {
      'name': name,
      'rootUri': Uri.directory(
        p.dirname(file.resolveSymbolicLinksSync()),
      ).toString(),
      'packageUri': 'lib/',
      'languageVersion': languageVersion,
    };
  }
  final target = File(p.join(root, '.dart_tool', 'package_config.json'));
  final contents = jsonEncode({
    'configVersion': 2,
    'packages': entries.values.toList(),
  });
  if (target.existsSync() && target.readAsStringSync() == contents) return;
  target.parent.createSync(recursive: true);
  final temporary = target.parent.createTempSync('kareki_package_config_');
  try {
    File(p.join(temporary.path, 'package_config.json'))
      ..writeAsStringSync(contents)
      ..renameSync(target.path);
  } finally {
    temporary.deleteSync(recursive: true);
  }
}
