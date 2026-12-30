import 'l10n/app_localizations.dart';
abstract class Consumer { void consume(AppLocalizations value); }
void invoke(void Function(AppLocalizations) callback, Consumer consumer) {
  callback(AppLocalizations.of(Object()));
  consumer.consume(AppLocalizations.of(Object()));
}
void main() {}
