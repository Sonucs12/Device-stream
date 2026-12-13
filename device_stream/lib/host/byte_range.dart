/// An inclusive byte range from an HTTP `Range` header.
class ByteRange {
  const ByteRange(this.start, this.end);

  final int start;
  final int end;

  int get length => end - start + 1;

  /// False when the range lies outside the file (HTTP 416).
  bool get isSatisfiable => start <= end;

  /// Returns null when the header is absent or unsupported, which means the
  /// whole file should be sent.
  static ByteRange? parse(String? header, int fileLength) {
    if (header == null) return null;
    final match = RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(header.trim());
    if (match == null) return null;
    final from = int.tryParse(match[1]!);
    final to = int.tryParse(match[2]!);
    final last = fileLength - 1;

    if (from == null) {
      if (to == null) return null;
      // "bytes=-500" means the final 500 bytes.
      final start = to >= fileLength ? 0 : fileLength - to;
      return ByteRange(start, last);
    }
    if (to != null && to < from) return null;
    return ByteRange(from, to == null || to > last ? last : to);
  }
}
