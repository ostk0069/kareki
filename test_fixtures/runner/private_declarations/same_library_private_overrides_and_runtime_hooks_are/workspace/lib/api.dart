abstract class _Base {
  void _method();
  int get value;
  set value(int input);
}
class _Impl extends _Base {
  @override
  void _method() {}
  @override
  int get value => 0;
  @override
  set value(int input) {}
  @override
  String toString() => 'impl';
  void call() {}
  Map<String, Object?> toJson() => {};
}
void run() => print(_Impl());
