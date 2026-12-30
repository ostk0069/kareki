class Table {}
class Column<T> {}
class Unrelated extends Table {
  Column<String> get message => Column<String>();
}
