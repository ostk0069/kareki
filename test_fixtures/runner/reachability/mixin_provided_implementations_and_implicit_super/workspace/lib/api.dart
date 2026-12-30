abstract class Contract { void save(); }
mixin Implementation { void save() => helper(); }
class Base { Base() { initialize(); } }
class A extends Base with Implementation implements Contract {}
void helper() {}
void initialize() {}
