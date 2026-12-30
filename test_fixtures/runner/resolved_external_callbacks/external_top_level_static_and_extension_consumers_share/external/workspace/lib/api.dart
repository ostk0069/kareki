R consume<R>(R Function(int) callback) => callback(1);
class Consumer { static R run<R>(R Function(int) callback) => callback(1); }
extension Apply on int { R apply<R>(R Function(int) callback) => callback(this); }
