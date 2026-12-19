import 'package:flutter/material.dart';
import '../l10n/app_locale.dart';
import '../l10n/lang_switcher.dart';
import '../wallet/key_manager.dart';
import 'nft_api.dart';
import 'nft_order_screen.dart';

/// Native in-app replica of shop.pool-pay.com's NFT buy flow: browse the 1554-item catalog,
/// pick an unsold item, pay PPC (from this wallet) or SOL (external wallet), give a Solana
/// destination address, and the buy-server mints straight to it -- same pattern as the website,
/// no wallet-adapter/Candy-Machine signing happens on-device.
class NftScreen extends StatefulWidget {
  final PpcWallet wallet;
  const NftScreen({super.key, required this.wallet});

  @override
  State<NftScreen> createState() => _NftScreenState();
}

class _NftScreenState extends State<NftScreen> {
  List<NftItem>? _items;
  Set<String> _sold = {};
  String? _error;
  String _query = '';
  String _activeCat = 'all';

  static const _cats = ['all', 'animal', 'dino', 'zodiac'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<NftItem> _filtered() {
    final items = _items;
    if (items == null) return const [];
    final q = _query.trim().toLowerCase();
    return items.where((it) {
      final matchesCat = _activeCat == 'all' || it.category == _activeCat;
      final matchesQuery = q.isEmpty || it.name.toLowerCase().contains(q);
      return matchesCat && matchesQuery;
    }).toList();
  }

  String _catLabel(String cat) {
    switch (cat) {
      case 'animal':
        return t('nftCatAnimal');
      case 'dino':
        return t('nftCatDino');
      case 'zodiac':
        return t('nftCatZodiac');
      default:
        return t('nftCatAll');
    }
  }

  Future<void> _load() async {
    try {
      final results =
          await Future.wait([NftApi.fetchCatalog(), NftApi.fetchSold()]);
      if (!mounted) return;
      setState(() {
        _items = results[0] as List<NftItem>;
        _sold = results[1] as Set<String>;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
      });
    }
  }

  Future<void> _pick(NftItem item) async {
    final currency = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.account_balance_wallet),
              title: Text(t('payFromWallet')),
              onTap: () => Navigator.of(context).pop('ppc'),
            ),
            ListTile(
              leading: const Icon(Icons.open_in_new),
              title: Text(t('externalSolWallet')),
              onTap: () => Navigator.of(context).pop('sol'),
            ),
          ],
        ),
      ),
    );
    if (currency == null || !mounted) return;
    try {
      final order = await NftApi.startOrder(item.key, currency, widget.wallet.addressString);
      if (!mounted) return;
      final result = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
            builder: (_) => NftOrderScreen(
                wallet: widget.wallet, order: order, item: item)),
      );
      if (result == true)
        _load(); // item now sold -- refresh so it drops out of the grid
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered();
    return Scaffold(
      appBar: AppBar(
          title: Text(t('nftGalleryTitle')), actions: const [LangSwitcher()]),
      body: _error != null
          ? Center(
              child: Padding(
                  padding: const EdgeInsets.all(24),
                  child:
                      Text(_error!, style: const TextStyle(color: Colors.red))))
          : _items == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: t('nftSearchHint'),
                          prefixIcon: const Icon(Icons.search),
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onChanged: (v) => setState(() {
                          _query = v;
                        }),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 8),
                      child: Wrap(
                        spacing: 6,
                        children: _cats.map((cat) {
                          return ChoiceChip(
                            label: Text(_catLabel(cat)),
                            selected: _activeCat == cat,
                            onSelected: (_) => setState(() {
                              _activeCat = cat;
                            }),
                          );
                        }).toList(),
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(child: Text(t('nftNoMatches')))
                          : GridView.builder(
                              padding: const EdgeInsets.all(8),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                mainAxisSpacing: 6,
                                crossAxisSpacing: 6,
                                childAspectRatio: 0.82,
                              ),
                              itemCount: filtered.length,
                              itemBuilder: (context, i) {
                                final item = filtered[i];
                                final isSold = _sold.contains(item.key) ||
                                    item.mintedAtSnapshot;
                                return GestureDetector(
                                  onTap: isSold ? null : () => _pick(item),
                                  child: Opacity(
                                    opacity: isSold ? 0.45 : 1.0,
                                    child: Column(
                                      children: [
                                        Expanded(
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                child: Image.network(
                                                  item.img,
                                                  fit: BoxFit.cover,
                                                  loadingBuilder:
                                                      (c, child, p) => p == null
                                                          ? child
                                                          : const Center(
                                                              child:
                                                                  CircularProgressIndicator(
                                                                      strokeWidth:
                                                                          2)),
                                                  errorBuilder: (c, e, s) =>
                                                      const Icon(
                                                          Icons.broken_image),
                                                ),
                                              ),
                                              if (isSold)
                                                Positioned(
                                                  bottom: 4,
                                                  right: 4,
                                                  child: Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 6,
                                                        vertical: 2),
                                                    decoration: BoxDecoration(
                                                        color: Colors.black54,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(4)),
                                                    child: Text(t('sold'),
                                                        style: const TextStyle(
                                                            color: Colors.white,
                                                            fontSize: 10)),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        Text(item.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style:
                                                const TextStyle(fontSize: 11)),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
    );
  }
}
