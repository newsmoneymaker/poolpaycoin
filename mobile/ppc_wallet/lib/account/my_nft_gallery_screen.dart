import 'package:flutter/material.dart';
import '../l10n/app_locale.dart';
import '../nft/nft_api.dart';

/// Full-page grid of every NFT this wallet has ever bought (already filtered to drop
/// expired/failed orders by the caller), pushed from the "show all" button on the account
/// screen's capped preview -- its own Scaffold means ordinary single-level page scrolling.
class MyNftGalleryScreen extends StatelessWidget {
  final List<MyNftOrder> items;
  const MyNftGalleryScreen({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('myAccountNfts'))),
      body: GridView.count(
        padding: const EdgeInsets.all(16),
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        children: items.map((o) => Column(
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
    );
  }
}
