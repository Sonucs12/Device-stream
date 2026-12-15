import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// A QR code on white, so that it scans in the dark theme too.
class QrCode extends StatelessWidget {
  const QrCode(this.data, {super.key, this.size = 220});

  final String data;
  final double size;

  @override
  Widget build(BuildContext context) => Center(
        child: QrImageView(
          data: data,
          size: size,
          backgroundColor: Colors.white,
        ),
      );
}
