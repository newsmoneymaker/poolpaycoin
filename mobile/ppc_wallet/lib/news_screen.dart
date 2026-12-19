import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'l10n/app_locale.dart';
import 'l10n/lang_switcher.dart';
import 'wallet/ppc_news_api.dart';

/// The app's own "News" page -- real coin facts about PoolPayCoin itself (algorithm, supply,
/// halving) plus the real PoolPayCoin-only entries from pool-pay.com's changelog (see
/// wallet/ppc_news_api.dart). A native in-app page, not a link out to the generic multi-coin
/// pool-pay.com hub. Deliberately separate from about_screen.dart (app features/privacy).
class NewsScreen extends StatefulWidget {
  const NewsScreen({super.key});

  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  List<PpcNewsItem>? _news;
  String? _newsError;

  @override
  void initState() {
    super.initState();
    _loadNews();
  }

  Future<void> _loadNews() async {
    try {
      final items = await PpcNewsApi.fetch();
      if (!mounted) return;
      setState(() { _news = items; _newsError = null; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _newsError = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('news')), actions: const [LangSwitcher()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(t('ppcCoinWhatHeading'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(t('ppcCoinWhatBody')),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse('https://explorer.pool-pay.com/'), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.travel_explore, size: 18),
                label: Text(t('blockExplorer')),
              ),
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse('https://github.com/newsmoneymaker/poolpaycoin'), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.code, size: 18),
                label: const Text('GitHub'),
              ),
            ],
          ),
          const Divider(height: 32),
          Text(t('ppcCoinNewsHeading'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(t('ppcCoinNewsNote'), style: const TextStyle(color: Colors.grey, fontSize: 12)),
          const SizedBox(height: 12),
          if (_news == null && _newsError == null) const Center(child: CircularProgressIndicator()),
          if (_newsError != null) Text(_newsError!, style: const TextStyle(color: Colors.red)),
          if (_news != null)
            ..._news!.map((item) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (item.date != null)
                      Text(item.date!, style: const TextStyle(color: Colors.grey, fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(item.text),
                  ],
                ),
              ),
            )),
        ],
      ),
    );
  }
}
