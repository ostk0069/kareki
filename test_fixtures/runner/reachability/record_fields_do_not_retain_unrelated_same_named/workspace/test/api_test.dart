void main() {
  final row = (1, flag: 2, action: (Object value) => print(value));
  print(row.flag);
  print(row.$1);
  print((row).flag);
  print((row).$1);
  row.action(row.flag);
  (row).action(row.$1);
  row..action(row.flag);
  (int, {int flag})? nullable = DateTime.now().isUtc ? null : (1, flag: 2);
  print(nullable?.flag);
  print(nullable?.$1);
}
