import 'l10n/l10n.dart';
L10n useL10n() => L10n.of(Object());
void main() { print(useL10n().used); }
