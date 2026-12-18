/// Show one automatic dialog per revision; allow manual review.
class OfferPromptGate {
  final _shown = <String, String>{};

  bool shouldShow(String device, String revision) =>
      revision.isNotEmpty && _shown[device] != revision;

  bool claim(String device, String revision) {
    if (!shouldShow(device, revision)) return false;
    _shown[device] = revision;
    return true;
  }

  void release(String device, String revision) {
    if (_shown[device] == revision) _shown.remove(device);
  }

  void retain(Iterable<String> devices) {
    final current = devices.toSet();
    _shown.removeWhere((device, _) => !current.contains(device));
  }
}
