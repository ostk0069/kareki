class Safe { Safe(this.callback); final int Function(int) callback; }
class Other {
  Other(this.callback);
  final int Function(int, {int optional}) callback;
  int invoke() => callback(1, optional: 7);
}
