import 'package:flutter/material.dart';
import '../l10n/app_locale.dart';
import '../l10n/lang_switcher.dart';
import '../wallet/key_manager.dart';
import 'buy_ppc_api.dart';
import 'buy_ppc_order_screen.dart';

class BuyPpcScreen extends StatefulWidget {
  final PpcWallet wallet;
  const BuyPpcScreen({super.key, required this.wallet});

  @override
  State<BuyPpcScreen> createState() => _BuyPpcScreenState();
}

class _BuyPpcScreenState extends State<BuyPpcScreen> {
  BuyRate? _rate;
  String? _error;
  final _usdController = TextEditingController(text: '5');
  String _currency = 'sol';
  bool _busy = false;

  static const _currencyLabels = {'sol': 'SOL', 'usdt': 'USDT (Solana)', 'usdt_bep20': 'USDT (BEP20)'};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rate = await BuyPpcApi.fetchRate();
      if (!mounted) return;
      setState(() { _rate = rate; _error = null; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); });
    }
  }

  Future<void> _buy() async {
    final usd = double.tryParse(_usdController.text.trim());
    if (_rate == null || usd == null || usd < _rate!.minUsd || usd > _rate!.maxUsd) {
      setState(() { _error = '${t('buyPpcAmountRange')} \$${_rate?.minUsd ?? 0}-\$${_rate?.maxUsd ?? 0}'; });
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final order = await BuyPpcApi.startOrder(usd, _currency, widget.wallet.addressString);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => BuyPpcOrderScreen(order: order)));
    } catch (e) {
      setState(() { _error = e.toString(); });
    } finally {
      if (mounted) setState(() { _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final usd = double.tryParse(_usdController.text.trim());
    final ppcPreview = (usd != null && _rate != null) ? usd / _rate!.ppcUsd : null;
    final payPreview = (usd != null && _rate != null)
        ? (_currency == 'sol' ? usd / _rate!.solUsd : usd)
        : null;

    return Scaffold(
      appBar: AppBar(title: Text(t('buyPpcTitle')), actions: const [LangSwitcher()]),
      body: _rate == null && _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, style: const TextStyle(color: Colors.red))))
          : _rate == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    TextField(
                      controller: _usdController,
                      decoration: InputDecoration(labelText: t('buyPpcAmountUsd'), border: const OutlineInputBorder(), prefixText: '\$'),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 16),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'sol', label: Text('SOL')),
                        ButtonSegment(value: 'usdt', label: Text('USDT (Solana)')),
                        ButtonSegment(value: 'usdt_bep20', label: Text('USDT (BEP20)')),
                      ],
                      selected: {_currency},
                      onSelectionChanged: (s) => setState(() { _currency = s.first; }),
                    ),
                    const SizedBox(height: 20),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${t('buyPpcYouGet')}: ${ppcPreview?.toStringAsFixed(2) ?? '--'} PPC', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 4),
                            Text('${t('buyPpcPayWith')}: ${payPreview?.toStringAsFixed(_currency == 'sol' ? 6 : 2) ?? '--'} ${_currencyLabels[_currency]}'),
                            const SizedBox(height: 8),
                            Text('1 SOL ≈ \$${_rate!.solUsd.toStringAsFixed(2)} · 1 PPC = \$${_rate!.ppcUsd}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                            Text(t('buyPpcRateNote'), style: const TextStyle(color: Colors.grey, fontSize: 12)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(t('buyPpcToThisWallet'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _busy ? null : _buy,
                      child: _busy ? const CircularProgressIndicator() : Text(t('buyPpcStart')),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center),
                    ],
                  ],
                ),
    );
  }
}
