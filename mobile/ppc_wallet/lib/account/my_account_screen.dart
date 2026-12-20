import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_locale.dart';
import '../l10n/lang_switcher.dart';
import '../nft/nft_api.dart';
import '../nft/nft_screen.dart';
import '../shop/download_helper.dart';
import '../shop/generate_api.dart';
import '../shop/generate_screen.dart';
import '../wallet/key_manager.dart';
import 'account_api.dart';
import 'login_screen.dart';
import 'subscription_screen.dart';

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
                  if (_nfts == null || _nfts!.isEmpty)
                    Text(t('myAccountNoNfts'), style: const TextStyle(color: Colors.grey))
                  else
                    // Fixed to ~2 rows tall (3 per row) and independently scrollable, instead of a
                    // shrinkWrap grid that grew this whole page taller with every NFT ever bought.
                    SizedBox(
                      height: 220,
                      child: Scrollbar(
                        thumbVisibility: true,
                        child: GridView.count(
                          crossAxisCount: 3,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          children: _nfts!.map((o) => Column(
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
                      ),
                    ),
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
                    else
                      // Fixed to ~3 rows tall and independently scrollable, instead of appending
                      // every past generation to this page and growing it taller each time.
                      SizedBox(
                        height: 240,
                        child: Scrollbar(
                          thumbVisibility: true,
                          child: ListView.builder(
                            itemCount: _archive.length,
                            itemBuilder: (context, i) {
                              final item = _archive[i];
                              final url = fileUrl(item.url);
                              return ListTile(
                                  leading: item.kind == 'image'
                                      ? SizedBox(width: 48, height: 48, child: Image.network(url, fit: BoxFit.cover))
                                      : Icon(item.kind == 'video' ? Icons.movie : Icons.audiotrack),
                                  title: Text(item.prompt, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  subtitle: Text('${item.kind} - ${item.at.toLocal()}'.split('.').first),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.download),
                                    tooltip: t('download'),
                                    onPressed: () => downloadGeneratedFile(context, url, item.kind),
                                  ),
                                  onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
                                );
                            },
                          ),
                        ),
                      ),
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
