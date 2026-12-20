import 'package:flutter/material.dart';
import '../l10n/app_locale.dart';
import '../l10n/lang_switcher.dart';
import '../nft/nft_api.dart';
import '../nft/nft_screen.dart';
import '../shop/archive_list_screen.dart';
import '../shop/generate_api.dart';
import '../shop/generate_screen.dart';
import '../wallet/key_manager.dart';
import 'account_api.dart';
import 'login_screen.dart';
import 'my_nft_gallery_screen.dart';
import 'subscription_screen.dart';

/// expired/failed NFT orders (the buyer never paid, or the order timed out) have nothing to show
/// the user -- surfacing them in "My account" just leaves confusing dead rows behind forever.
List<MyNftOrder> _visibleNfts(List<MyNftOrder> all) =>
    all.where((o) => o.status != 'expired' && o.status != 'error').toList();

const _nftPreviewCount = 6; // 2 rows x 3 per row
const _archivePreviewCount = 3;

/// "My account": everything this wallet (and, for the subscription section, this login) has
/// bought, in one place -- the NFT gallery, every AI-generation result made against this
/// wallet's standing code, and an active subscription pass with its expiry. Three independent
/// data sources (NFT buy-server, gen-shop, account-service), none of which existed as a combined
/// view before this screen.
class MyAccountScreen extends StatefulWidget {
  final PpcWallet wallet;
  const MyAccountScreen({super.key, required this.wallet});

  @override
  State<MyAccountScreen> createState() => _MyAccountScreenState();
}

class _MyAccountScreenState extends State<MyAccountScreen> {
  List<MyNftOrder>? _nfts;
  String? _code;
  CodeBalance? _codeBalance;
  List<ArchiveItem> _archive = [];
  AccountMe? _me;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; });
    final address = widget.wallet.addressString;
    final nfts = await NftApi.ordersByBuyer(address);
    final code = await GenerateApi.codeForWallet(address);
    CodeBalance? balance;
    List<ArchiveItem> archive = [];
    if (code != null) {
      try { balance = await GenerateApi.codeBalance(code); } catch (_) {}
      try { archive = await GenerateApi.archive(code); } catch (_) {}
    }
    AccountMe? me;
    if (AccountApi.isLoggedIn) {
      try { me = await AccountApi.me(); } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _nfts = nfts;
      _code = code;
      _codeBalance = balance;
      _archive = archive;
      _me = me;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('myAccount')), actions: const [LangSwitcher()]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(t('myAccountNfts'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Builder(builder: (context) {
                    final visible = _visibleNfts(_nfts ?? []);
                    if (visible.isEmpty) {
                      return Text(t('myAccountNoNfts'), style: const TextStyle(color: Colors.grey));
                    }
                    // Only a capped preview (2 rows) renders directly in this page's own scroll --
                    // no nested scrollable here, so dragging never gets swallowed before it reaches
                    // "subscription" further down. The rest is one tap away.
                    final preview = visible.take(_nftPreviewCount).toList();
                    return Column(
                      children: [
                        GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: 3,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          children: preview.map((o) => Column(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: o.img != null
                                    ? Image.network(o.img!, height: 72, width: 72, fit: BoxFit.cover)
                                    : Container(height: 72, width: 72, color: Colors.grey.shade300),
                              ),
                              const SizedBox(height: 4),
                              Text(o.itemName, style: const TextStyle(fontSize: 11), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text(o.status, style: TextStyle(fontSize: 10, color: o.status == 'minted' ? Colors.green : Colors.grey)),
                            ],
                          )).toList(),
                        ),
                        if (visible.length > _nftPreviewCount)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => MyNftGalleryScreen(items: visible)),
                              ),
                              child: Text('${t('showAll')} (${visible.length})'),
                            ),
                          ),
                      ],
                    );
                  }),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => NftScreen(wallet: widget.wallet)),
                    ).then((_) => _load()),
                    icon: const Icon(Icons.image),
                    label: Text(t('buyNft')),
                  ),
                  const Divider(height: 32),
                  Text(t('myAccountCredits'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (_code == null)
                    Text(t('myAccountNoCredits'), style: const TextStyle(color: Colors.grey))
                  else ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            const Icon(Icons.auto_awesome),
                            const SizedBox(width: 12),
                            Expanded(child: Text('${t('yourBalanceCredits')}: ${_codeBalance?.balance ?? '--'} ${t('credits')}')),
                            FilledButton.icon(
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => GenerateScreen(initialCode: _code)),
                              ).then((_) => _load()),
                              icon: const Icon(Icons.auto_awesome),
                              label: Text(t('generate')),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_archive.isEmpty)
                      Text(t('myAccountNoGenerations'), style: const TextStyle(color: Colors.grey))
                    else ...[
                      // Only a capped preview renders directly in this page's own scroll -- no
                      // nested scrollable here, so dragging never gets swallowed before it reaches
                      // "subscription" further down. The rest is one tap away.
                      ..._archive.take(_archivePreviewCount).map((item) => archiveTile(context, item)),
                      if (_archive.length > _archivePreviewCount)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => ArchiveListScreen(items: _archive)),
                            ),
                            child: Text('${t('showAll')} (${_archive.length})'),
                          ),
                        ),
                    ],
                  ],
                  const Divider(height: 32),
                  Text(t('myAccountSubscription'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (!AccountApi.isLoggedIn)
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => LoginScreen(wallet: widget.wallet)),
                      ).then((_) => _load()),
                      child: Text(t('myAccountLogInForSubscription')),
                    )
                  else if (_me == null || !_me!.subscriptionActive) ...[
                    Text(t('myAccountNoSubscription'), style: const TextStyle(color: Colors.grey)),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => SubscriptionScreen(wallet: widget.wallet)),
                      ).then((_) => _load()),
                      icon: const Icon(Icons.card_membership),
                      label: Text(t('buyPpcStart')),
                    ),
                  ] else
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            const Icon(Icons.verified, color: Colors.green),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${t('myAccountSubscriptionActiveUntil')}: ${_me!.subscriptionExpiresAt?.toLocal().toString().split('.').first ?? '--'}',
                                  ),
                                  if (_me!.subscriptionExpiresAt != null)
                                    Text(
                                      '${_me!.subscriptionExpiresAt!.difference(DateTime.now()).inDays} ${t('myAccountDaysLeft')}',
                                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
