class _Keep { const _Keep(); }
@_Keep()
void _annotated() => _dependency();
void _named() => _dependency();
void _dependency() {}
void run() {}
