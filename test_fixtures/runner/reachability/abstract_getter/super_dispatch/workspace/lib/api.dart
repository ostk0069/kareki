abstract class Contract {
  int get value;
  int get unused;
}
abstract class BaseContract { int get value; }
class Base implements BaseContract {
  @override int get value => 1;
  int get unused => 2;
}
class Adapter extends Base implements Contract {
  int readSuper() => super.value;
  int readThis() => this.value;
}
