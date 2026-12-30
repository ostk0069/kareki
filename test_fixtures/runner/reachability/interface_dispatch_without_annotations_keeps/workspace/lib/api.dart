abstract class Contract { void save(); }
class A implements Contract { void save() => usedHelper(); }
class B { void save() => deadHelper(); }
void usedHelper() {}
void deadHelper() {}
