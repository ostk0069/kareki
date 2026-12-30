import 'package:app/api.dart';
void main() {
  named(a: 1); positional(0, 1);
  final n = named; n(); final p = positional; p(0);
}
