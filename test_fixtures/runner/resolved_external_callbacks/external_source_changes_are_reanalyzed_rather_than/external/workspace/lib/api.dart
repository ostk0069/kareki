Function? saved;
Iterable<R> consume<R>(R Function(int) callback) sync* {
  yield callback(1);
  saved = callback;
}
