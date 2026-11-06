import 'dart:convert';
import 'dart:io';

/// Resolves a path inside the vendored `contracts/` folder whether the test
/// runs from the package root or the workspace root.
File contractsFile(String relative) {
  for (final base in ['contracts', 'packages/lamma_contracts/contracts']) {
    final f = File('$base/$relative');
    if (FileSystemEntity.typeSync(f.path) != FileSystemEntityType.notFound) return f;
  }
  throw StateError('contracts file not found: $relative');
}

Map<String, dynamic> readJson(String relative) =>
    jsonDecode(contractsFile(relative).readAsStringSync()) as Map<String, dynamic>;

List<Map<String, dynamic>> readFixtures() {
  final dir = contractsFile('fixtures');
  return Directory(dir.path)
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.json'))
      .map((f) => jsonDecode(f.readAsStringSync()) as Map<String, dynamic>)
      .toList()
    ..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
}
