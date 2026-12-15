/// Standard file sizes use two decimals for GB/TB.
String formatBytes(int bytes) => _formatBytes(bytes, largeDecimals: 2);

String _formatBytes(int bytes, {required int largeDecimals}) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final decimals = unit == 0 ? 0 : unit >= 3 ? largeDecimals : 1;
  return '${value.toStringAsFixed(decimals)} ${units[unit]}';
}

String formatSpeed(double bytesPerSecond) =>
    '${_formatBytes(bytesPerSecond.round(), largeDecimals: 1)}/s';

String formatDuration(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final time = '${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  return d.inHours > 0 ? '${d.inHours}:$time' : time;
}

/// Live progress chooses a unit for each amount independently.
String formatProgress(int done, int total, {bool finished = false}) {
  final decimals = finished ? 2 : 3;
  return '${_formatBytes(done, largeDecimals: decimals)} of '
      '${_formatBytes(total, largeDecimals: decimals)}';
}
