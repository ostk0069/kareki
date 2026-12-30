class Consumer {
  Consumer(this.callback);
  final int Function(int, {int optional}) callback;
  int invoke() => callback(1, optional: 7);
}
