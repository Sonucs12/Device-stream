/// Makes a file name received from another device safe to create locally.
String safeFileName(String name) {
  var clean = name
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_')
      .replaceAll(RegExp(r'[. ]+$'), '');
  if (clean.isEmpty) clean = 'file';
  if (clean.length > 120) clean = clean.substring(clean.length - 120);
  return clean;
}
