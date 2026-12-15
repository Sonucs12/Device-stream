String formatBytes(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  // Gigabytes get three decimals so a fast transfer visibly moves.
  final decimals = unit == 0 ? 0 : unit >= 3 ? 3 : 1;
  return '${value.toStringAsFixed(decimals)} ${units[unit]}';
}

String formatSpeed(double bytesPerSecond) =>
    '${formatBytes(bytesPerSecond.round())}/s';

String formatDuration(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final time = '${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  return d.inHours > 0 ? '${d.inHours}:$time' : time;
}

/// "0.412 GB of 1.501 GB": both numbers use the unit of the total, so the
/// first one keeps counting up instead of switching between MB and GB.
String formatProgress(int done, int total) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var unit = 0;
  var scale = 1.0;
  while (total / scale >= 1024 && unit < units.length - 1) {
    scale *= 1024;
    unit++;
  }
  final decimals = unit == 0 ? 0 : unit >= 3 ? 3 : 1;
  String show(int bytes) => (bytes / scale).toStringAsFixed(decimals);
  return '${show(done)} of ${show(total)} ${units[unit]}';
}
