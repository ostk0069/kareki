import 'package:alpha/api.dart' as a;
import 'package:alpha/api.dart' show Tag;
import 'package:beta/api.dart' as b;
void main() {
  a.Store().save();
  a.Store.named();
  a.save();
  b.Store? other;
  print(other);
  a.Box<int>().echo(1);
  a.Box<String>().echo('text');
  final props = a.Props();
  props.count = 1;
  print(props.count);
  props.value = 2;
  print(props.value);
  props.value += 1;
  props.value++;
  ++props.value; // prefix
  print(a.partValue());
  print('text'.tag());
  invoke(a.Implementation());
  localShadow();
}
void invoke(a.Contract contract) {
  contract.save(); // virtual
}
void localShadow() {
  void save() {}
  save();
}
