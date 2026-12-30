import 'package:flutter/widgets.dart';
class IconData { const IconData({String? fontPackage}); }
void main() { print(Icons.add); print(const IconData(fontPackage: 'unused_font')); }
