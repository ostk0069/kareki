void run() => Public().used();
class Public {
  void used() => _used();
  void _used() {}
  void _dead() {}
  Public();
  Public._dead();
}
