/// How many studies the pipeline processes at once.
const studiesAtOnce = 4;

/// Runs [work] over [items] with at most [limit] in flight at once, preserving
/// the order of [items] in the returned list.
Future<List<R>> runBounded<T, R>(
  List<T> items,
  Future<R> Function(T item) work, {
  int limit = studiesAtOnce,
}) async {
  if (items.isEmpty) return <R>[];
  if (limit < 1) {
    throw RangeError.value(limit, 'limit', 'Must be at least 1');
  }
  final results = List<R?>.filled(items.length, null);
  var nextIndex = 0;
  var failed = false;
  final workerCount = items.length < limit ? items.length : limit;

  Future<void> worker() async {
    while (!failed) {
      final index = nextIndex;
      if (index >= items.length) return;
      nextIndex = index + 1;
      try {
        results[index] = await work(items[index]);
      } on Object {
        failed = true;
        rethrow;
      }
    }
  }

  await Future.wait([for (var i = 0; i < workerCount; i++) worker()]);
  return [for (final result in results) result as R];
}
