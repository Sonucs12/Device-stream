import 'package:device_stream/core/formatters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const kb = 1024;
  const mb = kb * 1024;
  const gb = mb * 1024;
  const tb = gb * 1024;

  test('progress changes from bytes to KB, MB and GB independently of total', () {
    final total = (1.501 * gb).round();
    expect(formatProgress(0, total), '0 B of 1.501 GB');
    expect(formatProgress(125 * kb + 512, total), '125.5 KB of 1.501 GB');
    expect(formatProgress(412 * mb + (mb * 3 ~/ 10), total), '412.3 MB of 1.501 GB');
    expect(formatProgress(gb - kb * 205, total), '1023.8 MB of 1.501 GB');
    expect(formatProgress(gb + mb, total), '1.001 GB of 1.501 GB');
    expect(formatProgress(total, total), '1.501 GB of 1.501 GB');
  });

  test('live TB progress retains three decimals', () {
    expect(formatProgress(gb, tb + tb ~/ 4), '1.000 GB of 1.250 TB');
    expect(formatProgress(tb, tb + tb ~/ 4), '1.000 TB of 1.250 TB');
  });

  test('normal and completed sizes use two decimals for GB and TB', () {
    expect(formatBytes(125), '125 B');
    expect(formatBytes(kb), '1.0 KB');
    expect(formatBytes(mb), '1.0 MB');
    expect(formatBytes(gb + gb ~/ 2), '1.50 GB');
    expect(formatBytes(tb + tb ~/ 4), '1.25 TB');
    expect(formatProgress(gb, gb, finished: true), '1.00 GB of 1.00 GB');
    expect(formatProgress(tb, tb, finished: true), '1.00 TB of 1.00 TB');
  });

  test('speed uses one decimal independently of progress precision', () {
    expect(formatSpeed(18.4 * mb), '18.4 MB/s');
    expect(formatSpeed(1.5 * gb), '1.5 GB/s');
  });
}
