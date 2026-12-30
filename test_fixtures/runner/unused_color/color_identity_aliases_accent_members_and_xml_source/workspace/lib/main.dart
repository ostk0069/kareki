import 'gen/colors.gen.dart' as palette;
const alias = palette.ColorName.usedColor;
void main() {
  print(alias);
  print(palette.ColorName.brandAccent);
  print(palette.ColorName.accentOnlyAccent);
  print('dead_color');
  print('#123456');
  // palette.ColorName.deadColor
}
