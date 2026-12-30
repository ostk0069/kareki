abstract class Contract {
  int get used;
  int get unused;
}
class Adapter implements Contract {
  @override int get used => 1;
  @override int get unused => 2;
}
