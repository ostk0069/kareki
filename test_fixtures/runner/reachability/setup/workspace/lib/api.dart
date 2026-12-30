class A { void save() {} }
class B { void save() => deadHelper(); }
void deadHelper() {}
