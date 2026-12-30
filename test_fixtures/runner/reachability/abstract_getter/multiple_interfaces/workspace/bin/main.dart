import 'package:app/api.dart';
void read(Left a) => print(a.value);
void main() => read(Adapter());
