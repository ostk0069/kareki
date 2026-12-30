import 'package:core/contract.dart';
class Adapter implements Contract {
  @override String get used => 'used';
  @override String get unused => 'unused';
}
class Unrelated implements UnrelatedContract {
  @override String get used => 'unrelated';
}
void deadReader() => print(Adapter().unused);
