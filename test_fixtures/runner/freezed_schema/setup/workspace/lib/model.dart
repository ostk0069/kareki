import 'package:freezed_annotation/freezed_annotation.dart';
part 'model.freezed.dart';
@freezed
abstract class Model {
  const factory Model.dynamic({String? token}) = GeneratedModel;
  factory Model.manual() => const GeneratedModel();
}
@Freezed()
abstract class Other { const factory Other.variant() = GeneratedOther; }
class Freezed { const Freezed(); }
@Freezed()
abstract class Homonym { const factory Homonym.variant() = ManualTarget; }
class ManualTarget implements Homonym { const ManualTarget(); }
