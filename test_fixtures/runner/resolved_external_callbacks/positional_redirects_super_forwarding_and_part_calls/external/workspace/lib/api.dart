part 'part.dart';
typedef Builder = int Function(int, {int optional});
abstract class Route { factory Route(int ignored, Builder builder) = Child; }
class Base { Base(int ignored, this.callback); final Builder callback; }
class Child extends Base implements Route { Child(int ignored, Builder builder) : super(ignored, builder); }
