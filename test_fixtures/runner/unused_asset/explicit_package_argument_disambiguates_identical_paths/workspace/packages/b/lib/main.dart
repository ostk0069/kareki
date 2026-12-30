void consume(String path, {required String package}) {}
void font({required String fontFamily, required String fontPackage}) {}
void main() {
  consume('assets/images/used.png', package: 'a');
  font(fontFamily: 'UsedFont', fontPackage: 'a');
}
