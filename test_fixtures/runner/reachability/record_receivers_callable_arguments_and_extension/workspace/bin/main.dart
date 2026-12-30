import 'package:app/api.dart';
void main() {
  final row = makeRow();
  row.action(payload());
  makeRow().action(payload());
  print(row.doubled);
  row.show();
  print(row.toString());
}
