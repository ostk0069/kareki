dynamic input = {'x': 1};
class A { final value = input['x']; }
class Candidate { int operator [](String key) => 1; }
