abstract class Left {
  int get value;
  int get unused;
}
abstract class Right {
  int get value;
  int get unused;
}
class Adapter implements Left, Right {
  @override int get value => 1;
  @override int get unused => 2;
}
