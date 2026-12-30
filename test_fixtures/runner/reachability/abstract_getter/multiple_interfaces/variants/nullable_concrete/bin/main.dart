import 'package:app/api.dart';
void read(Adapter? a) => print(a?.value);
void main() => read(Adapter());
