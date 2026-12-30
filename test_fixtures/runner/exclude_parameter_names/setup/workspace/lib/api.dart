void render(Object context, Object contextValue, Object other) {
  print(other);
}

void configure({Object? context, Object? contextValue, Object? neverPassed}) {
  print(context);
  print(contextValue);
  print(neverPassed);
}
