abstract class Contract { set value(int value); }
class Base { Base.named() { initialize(); } }
class A extends Base implements Contract {
  A(this.field) : super.named();
  A.redirect() : this(1);
  final int field;
  set value(int value) { setterHelper(); }
}
void initialize() {}
void setterHelper() {}
