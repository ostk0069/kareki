import 'stub.dart' if (dart.library.html) 'browser.dart';
export 'package:meta/meta.dart'
    if (dart.library.io) 'package:collection/collection.dart';
part 'src/api_part.dart';

String platformName() => platformNameImpl;
