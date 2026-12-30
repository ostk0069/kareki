void run() => _Class().used();
class _Class {
  _Class();
  _Class._dead();
  void used() => _helper();
  void dead() {}
  int _field = 0;
  int get _getter => 0;
  set _setter(int value) {}
}
void _helper() {}
