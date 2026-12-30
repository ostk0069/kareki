class A {
  final value = initialize();
  void save() { final callback = () => helper(); callback(); }
}
int initialize() => 1;
void helper() {}
