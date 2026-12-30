void main() {
  int? entity = 1;
  print(entity!);
  void Function()? callback = DateTime.now().isUtc ? () {} : null;
  callback?.call();
}
