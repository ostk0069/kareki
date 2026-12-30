import 'package:app/api.dart';
void main() {
  final used = Used();
  print(used.entity!);
  print(Used().value!);
  print(used[0]!);
  int? entity = 1;
  print(entity!);
  Used? maybe = DateTime.now().isUtc ? used : null;
  print(maybe?.value!);
}
