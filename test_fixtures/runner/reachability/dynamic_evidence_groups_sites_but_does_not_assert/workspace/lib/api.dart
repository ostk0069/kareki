class A { int operator [](int index) => index; }
void read(dynamic input) {
  print(input['secret-literal-not-for-logs']);
  print(input['another']);
  print(input['a']['b']['c']);
}
