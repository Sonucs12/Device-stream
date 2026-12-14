import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// A small scanning window, as in payment apps. Returns the first code that
/// [accepts] approves.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, required this.accepts});

  final bool Function(String value) accepts;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _camera = MobileScannerController();
  final _wrongCode = ValueNotifier(false);
  bool _found = false;

  @override
  void dispose() {
    _camera.dispose();
    _wrongCode.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_found) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value == null) continue;
      if (widget.accepts(value)) {
        _found = true;
        Navigator.of(context).pop(value);
        return;
      }
      _wrongCode.value = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Scan QR code')),
      body: LayoutBuilder(
        builder: (context, constraints) => SizedBox.expand(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - 48).clamp(0.0, double.infinity).toDouble(),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 20,
                children: [
                  Text(
                    'Place the code inside the box',
                    style: theme.textTheme.titleMedium,
                  ),
                  Container(
                    width: 260,
                    height: 260,
                    clipBehavior: Clip.antiAlias,
                    foregroundDecoration: BoxDecoration(
                      border: Border.all(
                        color: theme.colorScheme.primary,
                        width: 4,
                      ),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: MobileScanner(
                      controller: _camera,
                      onDetect: _onDetect,
                      fit: BoxFit.cover,
                    ),
                  ),
                  ValueListenableBuilder(
                    valueListenable: _wrongCode,
                    builder: (_, wrong, _) => Text(
                      wrong
                          ? 'This is not the right DeviceStream code.'
                          : 'Scanning…',
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton.filledTonal(
                    onPressed: _camera.toggleTorch,
                    icon: const Icon(Icons.flashlight_on),
                    tooltip: 'Torch',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
