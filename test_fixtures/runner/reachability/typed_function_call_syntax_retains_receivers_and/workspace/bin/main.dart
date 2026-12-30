import 'package:app/api.dart';
void main() {
  final callback = makeCallback();
  callback.call(payload());
  (callback).call(payload());
  callback..call(payload());
  final tearOff = callback.call;
  tearOff(payload());
  final generic = identity;
  print(generic.call<int>(1));
  Callable().call();
}
