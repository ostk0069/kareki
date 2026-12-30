import 'l10n/app_localizations.dart';
class Unrelated { String get dead => 'not a translation'; }
void main() {
  print(AppLocalizations.of(Object()).used);
  print(Unrelated().dead);
  // AppLocalizations.of(context).dead
  print('l10n.dead');
}
