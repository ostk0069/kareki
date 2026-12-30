abstract class ParentContract { int get direct; }
abstract class Contract implements ParentContract {
  int get direct;
  int get implicit;
  int get cascade;
  int get pattern;
  int get bounded;
  int Function() get callable;
  int get testOnly;
  int get unused;
}
class Adapter implements Contract {
  @override final int direct = 1;
  @override int get implicit => 2;
  @override int get cascade => 3;
  @override int get pattern => 4;
  @override int get bounded => 5;
  @override int Function() get callable => () => 6;
  @override int get testOnly => 7;
  @override int get unused => 8;
  String readImplicit() => implicit.toString();
}
void readBounded<T extends Adapter>(T value) => print(value.bounded);
