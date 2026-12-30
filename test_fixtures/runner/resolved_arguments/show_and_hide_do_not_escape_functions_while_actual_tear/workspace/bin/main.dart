import 'package:app/export.dart' show target, callback;
import 'package:app/api.dart' hide hidden;
void main() { target(); final fn = callback; fn(value: 1); }
