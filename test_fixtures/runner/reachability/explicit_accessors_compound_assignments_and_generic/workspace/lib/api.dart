class A<T> {
  int get value => getterHelper();
  set value(int input) { setterHelper(); }
  T save(T input) => input;
}
int getterHelper() => 1;
void setterHelper() {}
class B { int get value => 2; void save() {} }
