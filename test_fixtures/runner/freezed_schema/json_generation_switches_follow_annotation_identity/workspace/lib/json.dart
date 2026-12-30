import 'package:freezed_annotation/freezed_annotation.dart' as actual;
part 'json.g.dart';
@actual.freezed
class JsonModel {
  JsonModel();
  factory JsonModel.fromJson(Map<String, dynamic> json) => JsonModel();
}
@actual.Freezed(fromJson: false, toJson: false)
class Disabled {
  Disabled();
  factory Disabled.fromJson(Map<String, dynamic> json) => Disabled();
}
@actual.Freezed(fromJson: false)
class Encoder {
  Encoder();
  factory Encoder.fromJson(Map<String, dynamic> json) => Encoder();
}
@actual.Freezed(fromJson: true, toJson: true)
class Explicit {
  Explicit();
  factory Explicit.fromJson(Map<String, dynamic> json) => Explicit();
}
@actual.freezed
class Block {
  Block();
  factory Block.fromJson(Map<String, dynamic> json) { return Block(); }
}
class Freezed { const Freezed(); }
@Freezed()
class HomonymJson {
  HomonymJson();
  factory HomonymJson.fromJson(Map<String, dynamic> json) => HomonymJson();
}
