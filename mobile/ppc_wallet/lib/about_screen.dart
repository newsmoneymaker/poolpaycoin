import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'l10n/app_locale.dart';
import 'l10n/lang_switcher.dart';
import 'news_screen.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  Widget _section(String heading, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heading, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(body),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('aboutTitle')), actions: const [LangSwitcher()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _section(t('aboutFeaturesHeading'), t('aboutFeaturesBody')),
          _section(t('aboutPrivacyHeading'), t('aboutPrivacyBody')),
          const Divider(height: 32),
          Text(t('aboutContactHeading'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('${t('developer')}: pool-pay.com'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse('mailto:admin@pool-pay.com')),
                icon: const Icon(Icons.email, size: 18),
                label: const Text('admin@pool-pay.com'),
              ),
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse('https://discord.com/invite/Bqwz43R'), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.forum, size: 18),
                label: Text(t('discord')),
              ),
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse('https://github.com/newsmoneymaker/poolpaycoin'), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.code, size: 18),
                label: const Text('GitHub'),
              ),
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse('https://pool-pay.com/'), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.public, size: 18),
                label: Text(t('website')),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const NewsScreen()),
                ),
                icon: const Icon(Icons.campaign, size: 18),
                label: Text(t('news')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
