import 'l10n/app_localizations.dart';
void consume(String Function(String) callback) { print(callback('x')); }
void main() {
  final l10n = AppLocalizations.of(Object());
  consume(l10n.hello);
  print(l10n.plural(n: 2));
  print(l10n.select('other'));
}
