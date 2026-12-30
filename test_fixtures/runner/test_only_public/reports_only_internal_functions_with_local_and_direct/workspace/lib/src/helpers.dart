import 'package:meta/meta.dart' as meta;

part 'helpers_part.dart';

int run() => fromPart() + exported() + annotated() + shared() +
    productionOnly() + Service().helper() + ignored();
int sorted() => 1;
int exported() => 2;
@meta.visibleForTesting
int annotated() => 3;
int shared() => 4;
int productionOnly() => 5;
int testsOnly() => 6;
// kareki: ignore=test_only_public
int ignored() => 7;

class Service {
  int helper() => 8;
}
