import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:coinlib/coinlib.dart';
import '../l10n/app_locale.dart';
import '../wallet/key_manager.dart';
import '../wallet/ppc_network.dart';
import '../wallet/send_tx.dart';
import '../wallet/wallet_api.dart';
import 'shop_api.dart';
import 'generate_screen.dart';
import 'order_watcher.dart';

class OrderScreen extends StatefulWidget {
  final PpcWallet wallet;
  final ShopOrder order;
  const OrderScreen({super.key, required this.wallet, required this.order});

  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  late ShopOrder _order;
  Timer? _poll;
  bool _payingFromWallet = false;
  bool _paymentSent = false;
  String? _payError;

  @override
  void initState() {
    super.initState();
    _order = widget.order;
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
    // Keeps checking even after this screen is left -- see order_watcher.dart.
    OrderWatcher.instance.watchShop(_order.orderId, knownCode: _order.code);
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final updated = await ShopApi.orderStatus(_order.orderId);
      if (!mounted) return;
      setState(() { _order = updated; });
      if (_order.status == 'fulfilled' || _order.status == 'expired') {
        _poll?.cancel();
      }
    } catch (_) {
      // transient network error, next tick retries
    }
  }

  // Falls back to copying the address/amount instead of doing nothing when no Solana wallet app
  // is installed to handle the solana: scheme (launchUrl throws or returns false in that case).
  Future<void> _openSolanaWallet(String solanaPayUri) async {
    try {
      final opened = await launchUrl(Uri.parse(solanaPayUri), mode: LaunchMode.externalApplication);
      if (opened) return;
    } catch (_) {
      // no app registered for the solana: scheme -- fall through to the manual-copy fallback
    }
    if (!mounted) return;
    await Clipboard.setData(ClipboardData(text: _order.address));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(t('noSolWalletFallback')),
    ));
  }

  Future<void> _payFromWallet() async {
    // Guards against a double-tap firing this twice before the disabled button has a chance to
    // repaint -- setState() updates _payingFromWallet immediately, but Flutter doesn't rebuild
    // (and thus doesn't swap onPressed to null) until the next frame, which a fast double-tap can
    // beat.
    if (_payingFromWallet) return;
    setState(() { _payingFromWallet = true; _payError = null; });
    try {
      final toAddress = Address.fromString(_order.address, ppcMainnet);
      if (toAddress is! P2WPKHAddress) throw Exception('unexpected address type from shop');

      final utxoResult = await WalletApi.fetchUtxos(widget.wallet.addressString);
      final feeRate = await WalletApi.fetchFeeRatePerKb();
      final amountAtomic = coinToAtomic(_order.amount);

      final built = await SendTxBuilder.build(
        wallet: widget.wallet,
        utxos: utxoResult.utxos,
        toAddress: toAddress,
        amountAtomic: amountAtomic,
        feeRatePerKb: feeRate,
      );
      await WalletApi.broadcast(built.rawHex);
      if (!mounted) return;
      setState(() { _paymentSent = true; });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('paymentSentWaiting'))),
      );
      _refresh();
    } catch (e) {
      setState(() { _payError = e.toString(); });
    } finally {
      if (mounted) setState(() { _payingFromWallet = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_order.status == 'fulfilled') {
      return Scaffold(
        appBar: AppBar(title: Text(t('paid'))),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.check_circle, color: Colors.green, size: 64),
              const SizedBox(height: 16),
              Text(t('yourRedemptionCode')),
              const SizedBox(height: 8),
              SelectableText(_order.code ?? '', style: const TextStyle(fontSize: 22, fontFamily: 'monospace')),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => Clipboard.setData(ClipboardData(text: _order.code ?? '')),
                icon: const Icon(Icons.copy),
                label: Text(t('copyCode')),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => GenerateScreen(initialCode: _order.code)),
                ),
                icon: const Icon(Icons.auto_awesome),
                label: Text(t('generateNow')),
              ),
            ],
          ),
        ),
      );
    }

    final isPpc = _order.currency == 'ppc';
    final solanaPayUri = 'solana:${_order.address}?amount=${_order.amount}';

    // Only blocks leaving mid-broadcast itself (a few seconds) -- used to also block for the
    // whole wait-for-confirmation stretch (can run several minutes), which was worse than just
    // letting people leave. A notification (see OrderWatcher) covers "don't miss it" instead; the
    // inline warning text below stays as a lighter-touch reminder.
    return PopScope(
      canPop: !_payingFromWallet,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('leavePaymentWarning'))),
        );
      },
      child: Scaffold(
        appBar: AppBar(title: Text('${t('pay')} ${_order.amount} ${_order.currency.toUpperCase()}')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(16),
                color: Colors.white,
                child: QrImageView(data: isPpc ? _order.address : solanaPayUri, size: 200),
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(_order.address, textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'monospace')),
            const SizedBox(height: 4),
            Text('${t('amountLabel')}: ${_order.amount} ${_order.currency.toUpperCase()}', textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text('${t('statusLabel')}: ${statusWithProgress(_order.status, _order.confirmations, _order.confirmationsNeeded)}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 20),
            if (isPpc)
              FilledButton.icon(
                // _paymentSent, not just _payingFromWallet -- the button used to re-enable the
                // instant a send succeeded (the order stays 'confirming' for a while, not
                // 'fulfilled'), so nothing stopped someone from paying the SAME order again, for
                // real, as many times as they tapped it.
                onPressed: (_payingFromWallet || _paymentSent) ? null : _payFromWallet,
                icon: const Icon(Icons.account_balance_wallet),
                label: _payingFromWallet
                    ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(t('payFromWallet')),
              )
            else
              OutlinedButton.icon(
                onPressed: () => _openSolanaWallet(solanaPayUri),
                icon: const Icon(Icons.open_in_new),
                label: Text(t('openInSolanaWallet')),
              ),
            if (_payError != null) ...[
              const SizedBox(height: 12),
              Text(_payError!, style: const TextStyle(color: Colors.red)),
            ],
            if (_paymentSent) ...[
              const SizedBox(height: 12),
              Text(t('leavePaymentWarning'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.orange)),
            ],
            const SizedBox(height: 12),
            Text(
              t('updatesAutomatically'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
