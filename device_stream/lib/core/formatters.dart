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
