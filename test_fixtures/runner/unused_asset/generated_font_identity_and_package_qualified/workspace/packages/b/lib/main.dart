import 'package:a/gen/fonts.gen.dart';
void consume(String path, {required String package}) {}
void main() {
  print(FontFamily.usedFont);
  const directory = 'assets/images/';
  consume('${directory}used.png', package: 'a');
}
