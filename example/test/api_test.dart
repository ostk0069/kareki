import 'package:kareki_example/src/labels.dart';
import 'package:kareki_example/test_only.dart';

void main() {
  final value = testOnlyHelper();
  assert(value.isNotEmpty);
  assert(normalizeLabel(' world ') == 'world');
}
