class _Point(final int _used, final int _dead) {
  int value() => _used;
}
void run() => print(_Point(1, 2).value());
