export 'src/exports.dart' show exported;

int directlyImportable() => 1;
int publicOperation() => directlyImportable();
