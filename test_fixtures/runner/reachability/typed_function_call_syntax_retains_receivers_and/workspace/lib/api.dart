void target(Object value) { print(value); }
void Function(Object) makeCallback() => target;
Object payload() => 1;
T identity<T>(T value) => value;
class Unrelated { void call() {} }
class Callable { void call() => helper(); }
void helper() {}
