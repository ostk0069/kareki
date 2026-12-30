part of 'api.dart';
void noop() {}
int invoke(Base value) {
  noop();
  (value.callback).call(1, optional: 7);
  return (value).callback(1, optional: 7);
}
