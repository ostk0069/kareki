part 'model_part.dart';
void save() {}
class Store {
  Store();
  Store.named();
  void save() {}
}
class Unrelated {
  void save() {}
}
class Box<T> {
  T echo(T value) => value;
}
class Props {
  int count = 0;
  int get value => count;
  set value(int next) { count = next; }
}
extension Tag on String {
  String tag() => this;
}
abstract class Contract {
  void save();
}
class Implementation implements Contract {
  @override
  void save() {}
}
