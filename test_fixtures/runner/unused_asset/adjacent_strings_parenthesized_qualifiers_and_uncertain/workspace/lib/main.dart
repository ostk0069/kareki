class Config { const Config(this.name); final String name; }
void consume(String path, {required String package}) {}
void main(List<String> args) {
  print('assets/' 'data.json');
  consume('assets/images/used.png', package: ('runner_fixture'));
  final config = Config(args.first);
  consume('assets/images/dead.png', package: (config).name);
}
