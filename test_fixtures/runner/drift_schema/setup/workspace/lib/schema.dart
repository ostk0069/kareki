import 'package:drift/drift.dart';

TextColumn columnFactory() => TextColumn();
class BaseMessages extends Table {
  TextColumn get inherited => columnFactory();
}
mixin ExtraColumns {
  TextColumn get mixed => columnFactory();
}
class Messages extends BaseMessages with ExtraColumns {
  TextColumn get message => columnFactory();
  late final ColumnBuilder<String> lateColumn = ColumnBuilder<String>();
  static final TextColumn staticColumn = TextColumn();
  String get unrelated => 'unused';
}
class UnusedTable extends Table {
  TextColumn get unusedColumn => TextColumn();
}
