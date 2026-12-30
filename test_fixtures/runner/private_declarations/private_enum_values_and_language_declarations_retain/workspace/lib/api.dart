enum _Status { used, dead }
mixin _Mixin { int value() => 1; }
class _Host with _Mixin {}
typedef _Alias = _Host;
extension _Extension on int { int twice() => this * 2; }
extension type _Wrapper(int value) {}
void run() {
  _Alias host = _Host();
  print(host.value());
  print(_Status.used);
  print(_Extension(1).twice());
  print(_Wrapper(1).value);
}
