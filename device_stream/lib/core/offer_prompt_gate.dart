/// A new offer revision may open one acceptance dialog. Repeated connection
/// notifications cannot open it again; explicit manual review is independent.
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
