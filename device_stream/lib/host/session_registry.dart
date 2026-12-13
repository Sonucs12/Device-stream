import '../core/random_token.dart';

/// One device that was given access.
class ClientSession {
  ClientSession._(this.name, this.address) : token = randomToken();

  final String name;
  final String address;
  final String token;
  DateTime lastSeen = DateTime.now();
  int streams = 0;
  bool revoked = false;

  /// Viewers ping every 10 seconds while they are browsing.
  bool get isActive =>
      streams > 0 || DateTime.now().difference(lastSeen).inSeconds < 25;
}

/// The devices allowed to read the current share.
class SessionRegistry {
  SessionRegistry(this.onChanged);

  static const _limit = 20;

  final void Function() onChanged;
  final _sessions = <ClientSession>[];

  /// Shown in the QR code and link. Replaced whenever a device is removed,
  /// so the removed device cannot use it again.
  String inviteCode = randomToken();

  List<ClientSession> get sessions => List.unmodifiable(_sessions);

  /// Returns null when too many devices are connected.
  ClientSession? add(String name, String address) {
    for (final session in _sessions) {
      if (session.name == name && session.address == address) return session;
    }
    if (_sessions.length >= _limit) return null;
    final session = ClientSession._(name, address);
    _sessions.add(session);
    onChanged();
    return session;
  }

  ClientSession? find(String token) {
    for (final session in _sessions) {
      if (_sameText(session.token, token)) return session;
    }
    return null;
  }

  bool isInvite(String code) => _sameText(inviteCode, code);

  void revoke(ClientSession session) {
    session.revoked = true;
    _sessions.remove(session);
    inviteCode = randomToken();
    onChanged();
  }

  /// Takes the same time wherever the first difference is.
  static bool _sameText(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
