import 'package:flutter/material.dart';
import 'app_locale.dart';

/// Small EN/RU toggle, dropped into an AppBar's actions -- language is a single global,
/// persisted preference, so one switcher per screen is enough; every other screen just reads
/// AppLocale.instance.lang via t() and gets rebuilt by the app-root AnimatedBuilder in main.dart.
class LangSwitcher extends StatelessWidget {
  const LangSwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.language),
      initialValue: AppLocale.instance.lang,
      onSelected: (v) => AppLocale.instance.setLang(v),
      itemBuilder: (context) => const [
        PopupMenuItem(value: 'en', child: Text('English')),
        PopupMenuItem(value: 'ru', child: Text('Русский')),
      ],
    );
  }
}
