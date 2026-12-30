class Consumer {
  Consumer(this.callback);
  final int Function({int used}) callback;
  int invoke() => callback(used: 1);
}
