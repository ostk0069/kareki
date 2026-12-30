void run() {
  final value = _Class._factory();
  value._value = 1;
  print(value._value);
  final callback = value._method;
  callback();
}
int _initialize() => 0;
class _Class {
  factory _Class._factory() = _Class._actual;
  _Class._actual();
  int _backing = _initialize();
  int get _value => _backing;
  set _value(int value) { _backing = value; }
  void _method() {}
}
