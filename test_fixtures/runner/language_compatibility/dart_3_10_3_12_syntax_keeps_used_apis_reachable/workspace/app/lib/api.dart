class Client {
  final String? endpoint;
  Client.named({String? endpoint}) : endpoint = endpoint;
}

Client buildClient() => .named(endpoint: 'localhost');

class Connection {
  final String? host;
  Connection({String? host}) : host = host;
}

Connection buildConnection() => .new(host: 'localhost');

extension type UserId(int value) {
  String format() => value.toString();
}

extension type DeadId(int value) {}

class Point {
  final int _x;
  Point({required this._x});
}
