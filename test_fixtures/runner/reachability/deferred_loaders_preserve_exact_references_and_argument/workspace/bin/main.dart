import 'package:app/api.dart' deferred as first;
import 'package:app/other.dart' deferred as second;
Future<void> main() async {
  await first.loadLibrary();
  final load = second.loadLibrary;
  await load();
  first.used(token: 'provided');
  second.used();
}
