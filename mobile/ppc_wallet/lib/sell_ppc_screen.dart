import 'package:flutter/material.dart';
import 'account/account_api.dart';
import 'account/login_screen.dart';
import 'account/subscription_screen.dart';
import 'l10n/app_locale.dart';
import 'l10n/lang_switcher.dart';
import 'nft/nft_screen.dart';
import 'shop/shop_screen.dart';
import 'wallet/key_manager.dart';

class SellPpcScreen extends StatelessWidget {
  final PpcWallet wallet;
  const SellPpcScreen({super.key, required this.wallet});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('sellPpcTitle')), actions: const [LangSwitcher()]),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewPadding.bottom),
        children: [
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => ShopScreen(wallet: wallet)),
              ),
              icon: const Icon(Icons.auto_awesome),
              label: Text(t('aiGeneration')),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => NftScreen(wallet: wallet)),
              ),
              icon: const Icon(Icons.image),
              label: Text(t('buyNft')),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AccountApi.isLoggedIn
                      ? SubscriptionScreen(wallet: wallet)
                      : LoginScreen(wallet: wallet),
                ),
              ),
              icon: const Icon(Icons.card_membership),
              label: Text(t('poolSubscription')),
            ),
          ),
        ],
      ),
    );
  }
}
