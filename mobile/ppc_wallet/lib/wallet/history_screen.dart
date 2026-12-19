import 'dart:async';
import 'package:flutter/material.dart';
import '../l10n/app_locale.dart';
import '../l10n/lang_switcher.dart';
import 'history_api.dart';
import 'key_manager.dart';
import 'wallet_api.dart';

class HistoryScreen extends StatefulWidget {
  final PpcWallet wallet;
  const HistoryScreen({super.key, required this.wallet});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<HistoryEntry>? _items;
  String? _error;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _load();
    // Keep this screen current while it's open, e.g. while waiting for a pool payout to land --
    // same "don't make the user press refresh" goal as WalletHome's own background poll.
    _pollTimer = Timer.periodic(const Duration(seconds: 25), (_) => _load());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final items = await HistoryApi.fetch(widget.wallet.addressString);
      if (!mounted) return;
      setState(() { _items = items; _error = null; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('transactionHistory')), actions: const [LangSwitcher()]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _error != null
            ? ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text(_error!, style: const TextStyle(color: Colors.red)))])
            : _items == null
                ? const Center(child: CircularProgressIndicator())
                : _items!.isEmpty
                    ? ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(t('noTransactionsYet'))))])
                    : ListView.builder(
                        itemCount: _items!.length,
                        itemBuilder: (context, i) {
                          final item = _items![i];
                          final isIn = item.direction == 'in';
                          final labelKey = switch (item.label) {
                            'pool_payout' => 'labelPoolPayout',
                            'received' => 'labelReceived',
                            _ => 'labelSent',
                          };
                          return ListTile(
                            leading: Icon(
                              item.label == 'pool_payout' ? Icons.bolt : (isIn ? Icons.call_received : Icons.call_made),
                              color: isIn ? Colors.green : Colors.red,
                            ),
                            title: Text('${isIn ? '+' : '-'}${formatCoinAmount(coinToAtomic(item.amount))} PPC'),
                            subtitle: Text('${t(labelKey)} · ${t('blockHeightShort')} ${item.height} · ${item.time.toLocal()}'.split('.').first),
                          );
                        },
                      ),
      ),
    );
  }
}
