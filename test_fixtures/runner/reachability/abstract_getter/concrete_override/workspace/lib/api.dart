class Base { int get value => 1; }
class Adapter extends Base { @override int get value => 2; }
abstract class Contract { int get value; }
class Other implements Contract { @override int get value => 3; }
extension Extra on String { int get value => 4; }
class Static { static int get value => 5; }
int get value => 6;
