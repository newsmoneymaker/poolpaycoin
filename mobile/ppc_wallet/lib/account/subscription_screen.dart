import 'package:flutter/material.dart';
import '../l10n/app_locale.dart';
import '../l10n/lang_switcher.dart';
import '../wallet/key_manager.dart';
import 'account_api.dart';
import 'subscription_order_screen.dart';

/// Pool fee-waiver subscription ("абонемент") -- requires a pool-pay.com
/// account login (same account as pool-pay.com), separate from the PPC
/// wallet itself which never needs a login.
class SubscriptionScreen extends StatefulWidget {
  final PpcWallet wallet;
  const SubscriptionScreen({super.key, required this.wallet});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  List<SubscriptionTier>? _tiers;
  AccountMe? _me;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        AccountApi.subscriptionPricing(),
        AccountApi.me(),
      ]);
      setState(() {
        _tiers = results[0] as List<SubscriptionTier>;
        _me = results[1] as AccountMe?;
        _error = null;
      });
    } catch (e) {
      setState(() { _error = e.toString(); });
    }
  }

  Future<void> _buy(SubscriptionTier tier) async {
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
      final order = await AccountApi.startSubscriptionOrder(tier.id, currency);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => SubscriptionOrderScreen(wallet: widget.wallet, order: order),
      ));
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('poolSubscription')), actions: const [LangSwitcher()]),
      body: _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
          : _tiers == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  children: [
                    if (_me != null && _me!.subscriptionActive)
                      Container(
                        margin: const EdgeInsets.all(16),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${t('subscriptionActiveUntil')} ${_me!.subscriptionExpiresAt?.toLocal()}'.split('.').first,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ..._tiers!.map((tier) => Card(
                          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: ListTile(
                            title: Text(tier.labelEn),
                            subtitle: Text('~\$${tier.usd}${tier.discountPct > 0 ? ' (${tier.discountPct}% off)' : ''}'),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text('${tier.ppc} PPC'),
                                Text('${tier.sol} SOL', style: const TextStyle(color: Colors.grey)),
                              ],
                            ),
                            onTap: () => _buy(tier),
                          ),
                        )),
                  ],
                ),
    );
  }
}
