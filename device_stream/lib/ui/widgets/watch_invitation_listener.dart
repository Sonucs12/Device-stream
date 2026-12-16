import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/settings_controller.dart';
import '../../core/tls_identity.dart';
import '../../host/offer_receiver.dart';
import '../../models/pairing_info.dart';
import '../../services/discovery_service.dart';
import '../../services/identity_store.dart';
import '../../services/network_service.dart';
import 'dialog_details.dart';

/// Advertise a viewer only while its Watch page is visible. Reuse the existing
/// encrypted offer receiver and verification dialog, with a distinct UDP port
/// so a Share invitation never appears in Transfers.
class WatchInvitationListener extends StatefulWidget {
  const WatchInvitationListener({super.key, required this.settings,
    required this.enabled, required this.onInvite, required this.child, this.activeTab});

  final SettingsController settings;
  final bool enabled;
  final ValueNotifier<bool>? activeTab;
  final Future<void> Function(PairingInfo) onInvite;
  final Widget child;

  @override
  State<WatchInvitationListener> createState() => _WatchInvitationListenerState();
}

class _WatchInvitationListenerState extends State<WatchInvitationListener>
    with WidgetsBindingObserver {
  OfferReceiver? _receiver;
  DiscoveryResponder? _discovery;
  Timer? _retry;
  bool _starting = false;
  bool _handling = false;
  bool _routeCurrent = false;
  int _generation = 0;

  bool get _active => mounted && (widget.activeTab?.value ?? true) &&
      widget.settings.value.discoverable && widget.enabled &&
      (WidgetsBinding.instance.lifecycleState == null ||
       WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed);
  bool get _canListen => _active && _routeCurrent && !_handling;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.activeTab?.addListener(_sync);
    widget.settings.addListener(_sync);
  }

  @override
  void didUpdateWidget(covariant WatchInvitationListener oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeTab != widget.activeTab) {
      oldWidget.activeTab?.removeListener(_sync);
      widget.activeTab?.addListener(_sync);
    }
    if (oldWidget.settings != widget.settings) {
      oldWidget.settings.removeListener(_sync);
      widget.settings.addListener(_sync);
    }
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeCurrent = ModalRoute.isCurrentOf(context) ?? true;
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _sync();

  void _sync() {
    if (!_active || (!_routeCurrent && !_handling)) {
      _retry?.cancel();
      _retry = null;
      _stop();
      return;
    }
    if (!_canListen) return;
    _retry ??= Timer.periodic(const Duration(seconds: 4), (_) => unawaited(_start()));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_canListen) unawaited(_start());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _stop() {
    _generation++;
    _handling = false;
    _discovery?.stop();
    _discovery = null;
    final receiver = _receiver;
    _receiver = null;
    if (receiver != null) unawaited(receiver.stop().catchError((Object _) {}));
  }

  Future<void> _start() async {
    if (!_canListen || _starting || _receiver != null) return;
    _starting = true;
    final generation = _generation;
    OfferReceiver? receiver;
    try {
      final addresses = await localAddresses(allowVpn: widget.settings.value.allowVpn);
      if (addresses.isEmpty || !_canListen || generation != _generation) return;
      final identity = await IdentityStore.instance.load();
      if (!_canListen || generation != _generation) return;
      receiver = await OfferReceiver.start(identity, approveNearby: (invite) async {
        if (!_canListen || generation != _generation) return false;
        _handling = true;
        _discovery?.stop();
        _discovery = null;
        final allowed = await approveFileOffer(context,
          deviceName: invite.name, code: verificationCode(invite.fingerprint),
          description: 'Wants to share files with you.',
        );
        if (generation != _generation) return false;
        if (!allowed || !_active) {
          _handling = false;
          // Complete the rejection before restarting the invitation server.
          Future<void>.delayed(const Duration(milliseconds: 300), () {
            if (mounted && generation == _generation) {
              _stop();
              _sync();
            }
          });
          return false;
        }
        return true;
      });
      if (!_canListen || generation != _generation) { await receiver.stop(); return; }
      _receiver = receiver;
      final info = receiver.info(const []);
      final responder = await DiscoveryResponder.start(
        name: widget.settings.value.deviceName, serverPort: info.port,
        fingerprint: info.fingerprint, listenPort: watchInvitationPort,
      );
      if (!_canListen || generation != _generation || _receiver != receiver) {
        responder.stop();
        if (_receiver == receiver) _stop();
        return;
      }
      _discovery = responder;
      unawaited(receiver.offer.then((invite) async {
        if (!mounted || generation != _generation || _receiver != receiver) return;
        _stop();
        if (_active) await widget.onInvite(invite);
        if (mounted) _sync();
      }));
    } catch (_) {
      if (_receiver == receiver) _stop();
      else if (receiver != null) await receiver.stop();
    } finally {
      _starting = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.activeTab?.removeListener(_sync);
    widget.settings.removeListener(_sync);
    _retry?.cancel();
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
