class A { A.named() { namedHelper(); } A() { unnamedHelper(); } }
A named() => .named();
A unnamed() => .new();
void namedHelper() {}
void unnamedHelper() {}
extension type UserId(int value) { String format() => formatHelper(value); }
String formatHelper(int value) => value.toString();
