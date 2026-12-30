class Constants {
  const Constants._();
  static const value = 1;
}
class _PrivateConstants {
  _PrivateConstants._();
  static const value = 2;
}
class Unused {
  Unused._();
  static const value = 3;
}
class Multiple {
  Multiple();
  Multiple._dead();
}
void run() {
  print(Constants.value);
  print(_PrivateConstants.value);
  print(Multiple());
}
