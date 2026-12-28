import 'package:kareki_example/api.dart';
import 'package:kareki_example/l10n/app_localizations_en.dart';
import 'package:kareki_example/parameters.dart';
import 'package:kareki_example/src/labels.dart';

void main() {
  greet('world');
  print(ExampleLocalizationsEn().greeting);
  print(Status.active);
  print(displayLabel('world'));

  // `port` is never passed at any call site in the workspace —
  // kareki flags it as `unused_parameter_optional`.
  buildUrl(host: 'example.com');

  // `unusedTwo` in the body of doWork is never referenced —
  // kareki flags it as `unused_parameter`.
  Service().doWork(1, 2);
}
