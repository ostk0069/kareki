import 'gen/assets.gen.dart';
import 'gen/fonts.gen.dart';
void main() {
  final images = Assets.images;
  print(images.used.image());
  print(FontFamily.usedFont);
  // Assets.images.dead
  print('Assets.images.dead');
}
