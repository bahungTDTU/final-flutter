/// Serializes local-storage writes so an older snapshot can never land after a
/// newer one. A failed write is remembered until a later write succeeds.
class WriteQueue {
  Future<void> _tail = Future.value();
  bool _failed = false;

  bool get failed => _failed;

  /// Completes once every write queued so far has finished, failed or not.
  Future<void> settled() => _tail.catchError((_) {});

  Future<void> run(Future<void> Function() action) {
    final write = settled().then((_) async {
      try {
        await action();
        _failed = false;
      } catch (_) {
        _failed = true;
        rethrow;
      }
    });
    _tail = write;
    return write;
  }
}
