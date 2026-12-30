import 'l10n/app_localizations.dart';
String read<T extends AppLocalizations>(T value) => value.used;
void recursive<T extends Comparable<T>>(T value) { print(value); }
void main() {
  final AppLocalizations(:used) = AppLocalizations.of(Object());
  print(used);
  print(read(AppLocalizations.of(Object())));
  recursive(1);
}
