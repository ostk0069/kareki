class A {
  A operator +(Object other) { plusHelper(); return this; }
  A operator -() { minusHelper(); return this; }
  int operator [](int index) => readHelper();
  void operator []=(int index, int value) { writeHelper(); }
  int get value => patternHelper();
  set value(int value) { setterHelper(); }
}
void plusHelper() {}
void minusHelper() {}
int readHelper() => 1;
void writeHelper() {}
int patternHelper() => 1;
void setterHelper() {}
enum Choice { first.named(); const Choice.named(); }
/// Documentation alone must not keep [dead] alive.
void documented() {}
void dead() {}
