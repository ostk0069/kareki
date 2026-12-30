import 'package:app/api.dart';
void main() { final a = A<int>(); a.value++; a.save(1); A<String>().save('x'); B(); }
