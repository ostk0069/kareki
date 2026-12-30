part of 'api.dart';
Iterable<R> consume<R>(R Function(int) callback) sync* { yield callback(1); }
