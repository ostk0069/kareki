int helper() => 1;
class Used {
  final int? entity = 1;
  int? get value => helper();
  int? operator [](int index) => helper();
}
class Unrelated { final int? entity = 1; int? get value => 2; }
