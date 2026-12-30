Function? saved;
class Safe { static void consume(int Function(int) callback) { callback(1); } }
class Unsafe { static void consume(int Function(int) callback) { saved = callback; } }
