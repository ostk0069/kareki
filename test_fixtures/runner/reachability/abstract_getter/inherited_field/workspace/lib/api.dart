abstract class Contract { String get value; }
abstract class OtherContract { String get value; }
class Base { final String value = 'value'; }
class Adapter extends Base implements Contract {}
class OtherAdapter extends Base implements OtherContract {}
