abstract class Contract {
  int get initialized;
  int get compound;
  set compound(int value);
  int get writeOnly;
  set writeOnly(int value);
}
class Adapter implements Contract {
  @override int get initialized => 1;
  @override int compound = 2;
  @override int writeOnly = 3;
}
class Holder {
  final int stored = Adapter().initialized;
}
