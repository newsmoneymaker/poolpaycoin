import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../l10n/app_locale.dart';

/// Saves a generated image/video/audio file into the app's own external-files folder (no
/// runtime permission needed on modern Android, unlike the public Downloads/gallery
/// collections) -- reachable from any file manager under Android/data/<package>/files/
/// ppc_generated/. Good enough for "get it onto the phone"; a true gallery/Downloads save would
/// need the `gal` plugin + media permissions, not done here. Shared by the Generate screen's own
/// result/archive and "My account"'s cross-code archive -- same files, same save behaviour.
Future<void> downloadGeneratedFile(BuildContext context, String url, String kind) async {
  try {
    final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 60));
    if (res.statusCode != 200) throw Exception('download failed (${res.statusCode})');
    final dir = await getExternalStorageDirectory();
    if (dir == null) throw Exception('no external storage available');
    final outDir = Directory('${dir.path}/ppc_generated');
    await outDir.create(recursive: true);
    final ext = Uri.parse(url).path.split('.').last;
    final filename = '${kind}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final file = File('${outDir.path}/$filename');
    await file.writeAsBytes(res.bodyBytes);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${t('savedTo')} ${file.path}')));
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${t('downloadFailed')}: $e')));
  }
}
