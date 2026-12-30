import 'dart:convert' as convert;
void main() {
  final root = convert.json.decode('{}');
  final alias = (root);
  final child = alias['a'];
  print(child['b']['c'] as String?);
  print((root['groups']['flags']['parameters'] as Map).keys);
  print(((convert.jsonDecode('{}'))!['a'] as List)[0] as int);
  print((convert.jsonDecode('{}') as Map)['a']['b'] as String);
  print((convert.json).decode('{}')['a'] as bool);
}
