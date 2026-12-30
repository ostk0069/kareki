import 'package:freezed_annotation/freezed_annotation.dart' as actual;
@actual.Freezed()
abstract class Prefixed { const factory Prefixed.variant() = Target; }
class Target implements Prefixed { const Target(); }
