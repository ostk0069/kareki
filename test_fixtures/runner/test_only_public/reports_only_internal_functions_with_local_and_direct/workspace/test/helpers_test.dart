import 'package:runner_fixture/client.dart';
import 'package:runner_fixture/src/helpers.dart';

void main() {
  print(sorted() + fromPart() + exported() + annotated() + shared() +
      testsOnly() + Service().helper() + directlyImportable() + ignored());
}
