/// Blocks an address for a minute after repeated wrong codes or tokens.
class FailureLimiter {
  static const _limit = 10;
  static const _window = Duration(minutes: 1);

  final _failures = <String, List<DateTime>>{};

  bool isBlocked(String address) {
    final list = _failures[address];
    if (list == null) return false;
    final oldest = DateTime.now().subtract(_window);
    list.removeWhere((time) => time.isBefore(oldest));
    return list.length >= _limit;
  }

  void fail(String address) =>
      (_failures[address] ??= []).add(DateTime.now());
}
