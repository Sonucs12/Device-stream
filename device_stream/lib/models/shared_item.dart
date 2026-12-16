/// Immutable display metadata from the validated share roots.
class SharedItem {
  const SharedItem(this.name, {required this.isDirectory});

  final String name;
  final bool isDirectory;
}
