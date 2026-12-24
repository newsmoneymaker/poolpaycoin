import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_locale.dart';
import 'download_helper.dart';
import 'generate_api.dart';

/// Full-page list of every past AI generation, pushed from the "show all" button on the
/// account/generate screens' capped preview -- its own Scaffold means ordinary single-level page
/// scrolling, with no ancestor ListView around it to fight over the drag gesture.
class ArchiveListScreen extends StatelessWidget {
  final List<ArchiveItem> items;
  const ArchiveListScreen({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('archive'))),
      body: ListView.builder(
        itemCount: items.length,
        itemBuilder: (context, i) => archiveTile(context, items[i]),
      ),
    );
  }
}

Widget archiveTile(BuildContext context, ArchiveItem item) {
  final url = fileUrl(item.url);
  return ListTile(
    leading: (item.kind == 'image' || item.kind == 'rembg' || item.kind == 'upscale')
        ? SizedBox(width: 48, height: 48, child: Image.network(url, fit: BoxFit.cover))
        : Icon(item.kind == 'video'
            ? Icons.movie
            : (item.kind == 'transcribe' || item.kind == 'ocr' || item.kind == 'translate' || item.kind == 'grammar')
                ? Icons.description
                : Icons.audiotrack),
    title: Text(
      item.kind == 'transcribe' ? '${item.durationSec ?? 0}s'
          : item.kind == 'ocr' ? '${item.pageCount ?? 0}pg'
          : item.prompt,
      maxLines: 1, overflow: TextOverflow.ellipsis,
    ),
    subtitle: Text('${item.kind} - ${item.at.toLocal()}'.split('.').first),
    trailing: IconButton(
      icon: const Icon(Icons.download),
      tooltip: t('download'),
      onPressed: () => downloadGeneratedFile(context, url, item.kind),
    ),
    onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
  );
}
