Object payload() => 1;
({int flag, void Function(Object) action}) makeRow() => (flag: 1, action: consume);
void consume(Object value) { print(value); }
extension RecordTools on ({int flag, void Function(Object) action}) {
  int get doubled => flag * 2;
  void show() { print(doubled); }
}
