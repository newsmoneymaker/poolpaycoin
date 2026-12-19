import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../l10n/app_locale.dart';

/// Scans a PPC address QR (the same plain-address QR ReceiveScreen shows) and pops the result
/// back to the caller. Used from SendScreen's address field so a sender doesn't have to type out
/// a long bech32 address by hand.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  bool _handled = false;

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null || raw.isEmpty) continue;
      _handled = true;
      // Tolerate a "ppc:<address>" URI form too, not just the bare address ReceiveScreen's QR encodes.
      final value = raw.startsWith('ppc:') ? raw.substring(4) : raw;
      Navigator.of(context).pop(value.trim());
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('scanQrTitle'))),
      body: MobileScanner(onDetect: _onDetect),
    );
  }
}
