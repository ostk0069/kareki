Iterable<int> consume(int Function(int, {int used}) callback) sync* {
  yield callback(1, used: 7);
}
