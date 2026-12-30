class A { A(); A.unused() { deadHelper(); } void save() {} }
void deadHelper() {}
