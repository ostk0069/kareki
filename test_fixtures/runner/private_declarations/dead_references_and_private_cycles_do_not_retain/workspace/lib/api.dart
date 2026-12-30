void run() {}
void dead() => _helper();
void _helper() {}
void _first() => _second();
void _second() => _first();
