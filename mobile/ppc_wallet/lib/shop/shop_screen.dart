import 'package:flutter/material.dart';
import '../l10n/app_locale.dart';
import '../l10n/lang_switcher.dart';
import '../wallet/key_manager.dart';
import 'shop_api.dart';
import 'order_screen.dart';
import 'generate_screen.dart';

/// Storefront for shop.pool-pay.com's AI-generation credits -- the only
/// product with a real, already-live PPC/SOL payment backend at the moment.
/// Pays in PPC via the in-app wallet, or in SOL via an external wallet (this
/// app holds no Solana keys).
class ShopScreen extends StatefulWidget {
  final PpcWallet wallet;
  const ShopScreen({super.key, required this.wallet});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  List<ShopTier>? _tiers;
  String? _error;
  WalletBalance? _balance;

  @override
  void initState() {
    super.initState();
    _load();
    _loadBalance();
  }

  Future<void> _load() async {
    try {
      final tiers = await ShopApi.fetchTiers();
      setState(() { _tiers = tiers; _error = null; });
    } catch (e) {
      setState(() { _error = e.toString(); });
    }
  }

  // The wallet's own address doubles as a login (see gen-shop's /wallet/balance) -- no code to
  // type/paste for purchases made from THIS wallet; only a gifted/foreign code still needs that.
  Future<void> _loadBalance() async {
    try {
      final balance = await ShopApi.walletBalance(widget.wallet.addressString);
      if (!mounted) return;
      setState(() { _balance = balance; });
    } catch (_) {
      // non-fatal -- the tier list below still works even if this check fails
    }
  }

  Future<void> _pick(ShopTier tier) async {
    final currency = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text('${t('pay')} ${tier.ppc} PPC'),
              subtitle: Text(t('payFromWallet')),
              onTap: () => Navigator.pop(context, 'ppc'),
            ),
            ListTile(
              title: Text('${t('pay')} ${tier.sol} SOL'),
              subtitle: Text(t('externalSolWallet')),
              onTap: () => Navigator.pop(context, 'sol'),
            ),
          ],
        ),
      ),
    );
    if (currency == null || !mounted) return;
    try {
      final order = await ShopApi.startOrder(tier.credits, currency, buyerAddress: widget.wallet.addressString);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => OrderScreen(wallet: widget.wallet, order: order),
      ));
      _loadBalance(); // credits may have landed on this wallet while that screen was open
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('shopTitle')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const GenerateScreen()),
            ),
            child: Text(t('iHaveGiftCode')),
          ),
          const LangSwitcher(),
        ],
      ),
      body: _error != null
          ? Center(child: Text(_error!))
          : _tiers == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  children: [
                    if (_balance != null && _balance!.balance > 0)
                      Card(
                        margin: const EdgeInsets.all(12),
                        color: Theme.of(context).colorScheme.primaryContainer,
                        child: ListTile(
                          title: Text('${t('yourBalanceCredits')}: ${_balance!.balance} ${t('credits')}'),
                          subtitle: Text(t('walletTiedNoCode')),
                          trailing: FilledButton.icon(
                            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => GenerateScreen(initialCode: _balance!.code),
                            )),
                            icon: const Icon(Icons.auto_awesome),
                            label: Text(t('generate')),
                          ),
                        ),
                      ),
                    ..._tiers!.map((tier) => Card(
                          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: ListTile(
                            title: Text('${tier.credits} ${t('credits')}'),
                            subtitle: Text('~\$${tier.usd}${tier.discount > 0 ? ' (${(tier.discount * 100).round()}% off)' : ''}'),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text('${tier.ppc} PPC'),
                                Text('${tier.sol} SOL', style: const TextStyle(color: Colors.grey)),
                              ],
                            ),
                            onTap: () => _pick(tier),
                          ),
                        )),
                  ],
                ),
    );
  }
}
