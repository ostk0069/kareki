class Point.named(final int usedField, final int unusedField, int unusedInput) {
  int read() => usedField;
}

enum Status({int? code, int? unusedCode}) {
  active(code: 1),
  inactive();
}

Point makePoint() => Point.named(1, 2, 3);
