import 'facade.dart' as loc;
loc.AppLocalizations useL10n() => loc.AppLocalizations.of(Object());
extension ContextL10n on Object { loc.AppLocalizations get l10n => useL10n(); }
class Holder {
  Holder(this.value);
  final loc.AppLocalizations value;
  String get text => value.used;
}
String read(loc.AppLocalizations value) => value.used;
void main() {
  print(Object().l10n.used);
  print(Holder(useL10n()).text);
  print(read(useL10n()));
}
