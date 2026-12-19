import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_locale.dart';
import 'buy_ppc_api.dart';

const _usdtMint = 'Es9vMFrzaCERmJfrF4H2FYD4KCoNkY11McCe8BenwNYB';
const _bep20UsdtContract = '0x55d398326f99059fF775485246999027B3197955';
const _currencyLabels = {'sol': 'SOL', 'usdt': 'USDT (Solana)', 'usdt_bep20': 'USDT (BEP20)'};

class BuyPpcOrderScreen extends StatefulWidget {
  final BuyOrder order;
  const BuyPpcOrderScreen({super.key, required this.order});

  @override
  State<BuyPpcOrderScreen> createState() => _BuyPpcOrderScreenState();
}

class _BuyPpcOrderScreenState extends State<BuyPpcOrderScreen> {
  late BuyOrder _order;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _order = widget.order;
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final updated = await BuyPpcApi.orderStatus(_order.orderId);
      if (!mounted) return;
      setState(() { _order = updated; });
      if (_order.status == 'fulfilled' || _order.status == 'expired' || _order.status == 'error') {
        _poll?.cancel();
      }
    } catch (_) {
      // transient network error, next tick retries
    }
  }

  Future<void> _openInWallet(String uri) async {
    try {
      final opened = await launchUrl(Uri.parse(uri), mode: LaunchMode.externalApplication);
      if (opened) return;
    } catch (_) {
      // no app registered for this URI scheme -- fall through to the manual-copy fallback
    }
    if (!mounted) return;
    await Clipboard.setData(ClipboardData(text: _order.address));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('noSolWalletFallback'))));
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
              Text('${_order.ppcAmount} PPC', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(t('buyPpcSent')),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(t('close'))),
            ],
          ),
        ),
      );
    }

    String payUri;
    switch (_order.currency) {
      case 'sol':
        payUri = 'solana:${_order.address}?amount=${_order.amount}';
        break;
      case 'usdt':
        payUri = 'solana:${_order.address}?amount=${_order.amount}&spl-token=$_usdtMint';
        break;
      default: // usdt_bep20 -- EIP-681, the format Trust Wallet/MetaMask mobile scan for a token transfer
        final atomicAmount = BigInt.from((_order.amount * 1e6).round()) * BigInt.from(10).pow(12);
        payUri = 'ethereum:$_bep20UsdtContract@56/transfer?address=${_order.address}&uint256=$atomicAmount';
    }
    final currencyLabel = _currencyLabels[_order.currency] ?? _order.currency.toUpperCase();

    return Scaffold(
      appBar: AppBar(title: Text('${t('pay')} ${_order.amount} $currencyLabel')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              color: Colors.white,
              child: QrImageView(data: payUri, size: 200),
            ),
          ),
          const SizedBox(height: 12),
          SelectableText(_order.address, textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'monospace')),
          if (_order.currency == 'usdt_bep20') ...[
            const SizedBox(height: 4),
            Text(t('bep20NetworkNote'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.orange, fontSize: 12)),
          ],
          const SizedBox(height: 4),
          Text('${t('amountLabel')}: ${_order.amount} $currencyLabel', textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text('${t('buyPpcYouGet')}: ${_order.ppcAmount} PPC', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text('${t('statusLabel')}: ${_order.status}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => _openInWallet(payUri),
            icon: const Icon(Icons.open_in_new),
            label: Text(_order.currency == 'usdt_bep20' ? t('openInWallet') : t('openInSolanaWallet')),
          ),
          const SizedBox(height: 12),
          Text(t('updatesAutomatically'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }
}
