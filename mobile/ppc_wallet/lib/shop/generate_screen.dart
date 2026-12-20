import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_locale.dart';
import '../l10n/lang_switcher.dart';
import 'download_helper.dart';
import 'generate_api.dart';

/// AI generation (image/video/TTS/music) spent against a redemption code
/// bought via the Shop tab's credit packages. Video/audio playback is kept
/// to "open externally" rather than an embedded player, to avoid pulling in
/// a video/audio-player dependency for a v1.
class GenerateScreen extends StatefulWidget {
  final String? initialCode;
  const GenerateScreen({super.key, this.initialCode});

  @override
  State<GenerateScreen> createState() => _GenerateScreenState();
}

class _GenerateScreenState extends State<GenerateScreen> {
  final _codeController = TextEditingController();
  final _promptController = TextEditingController();
  String _kind = 'image';
  String _resolution = '360p';
  String _musicLength = 'clip';
  String? _voice;
  bool _mobileFormat = false;

  CodeBalance? _balance;
  List<ArchiveItem> _archive = [];
  GenerateVoices? _voices;
  GenerateCosts? _costs;
  bool _busy = false;
  String? _lastResultUrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialCode != null) _codeController.text = widget.initialCode!;
    GenerateApi.fetchVoices().then((v) {
      if (!mounted) return;
      setState(() { _voices = v; _voice = v.female.keys.first; });
    });
    GenerateApi.fetchCosts().then((c) {
      if (!mounted) return;
      setState(() { _costs = c; });
    }).catchError((_) {
      // Silently failing here (e.g. a transient network blip) used to mean the cost line simply
      // never appeared, with nothing telling the user why -- they'd only find out the real price
      // after generating, when it was already deducted. Retrying once covers the common case; if
      // it still fails the Generate button's own error path is the fallback.
      if (!mounted) return;
      Future.delayed(const Duration(seconds: 3), () {
        if (!mounted) return;
        GenerateApi.fetchCosts().then((c) {
          if (mounted) setState(() { _costs = c; });
        }).catchError((_) {});
      });
    });
    if (widget.initialCode != null) _checkCode();
  }

  Future<void> _checkCode() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.isEmpty) return;
    try {
      final balance = await GenerateApi.codeBalance(code);
      final archive = await GenerateApi.archive(code);
      if (!mounted) return;
      setState(() { _balance = balance; _archive = archive; _error = null; });
    } catch (e) {
      setState(() { _error = e.toString(); _balance = null; });
    }
  }

  Future<void> _generate() async {
    final code = _codeController.text.trim().toUpperCase();
    final prompt = _promptController.text.trim();
    if (code.isEmpty || prompt.isEmpty) {
      setState(() { _error = t('enterCodeAndPrompt'); });
      return;
    }
    setState(() { _busy = true; _error = null; _lastResultUrl = null; });
    try {
      final url = await GenerateApi.generate(
        kind: _kind,
        code: code,
        prompt: prompt,
        mobileFormat: _mobileFormat,
        resolution: _resolution,
        voice: _voice,
        length: _musicLength,
      );
      setState(() { _lastResultUrl = url; });
      await _checkCode(); // refresh balance + archive
    } catch (e) {
      setState(() { _error = e.toString(); });
    } finally {
      if (mounted) setState(() { _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('aiGenerationTitle')), actions: const [LangSwitcher()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _codeController,
                  decoration: InputDecoration(labelText: t('redemptionCode'), border: const OutlineInputBorder()),
                  textCapitalization: TextCapitalization.characters,
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(onPressed: _checkCode, child: Text(t('check'))),
            ],
          ),
          if (_balance != null) ...[
            const SizedBox(height: 8),
            Text('${t('yourBalanceCredits')}: ${_balance!.balance} ${t('credits')}', style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
          const SizedBox(height: 16),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'image', label: Text(t('tabImage'))),
              ButtonSegment(value: 'video', label: Text(t('tabVideo'))),
              ButtonSegment(value: 'tts', label: Text(t('tabTts'))),
              ButtonSegment(value: 'music', label: Text(t('tabMusic'))),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() { _kind = s.first; }),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _promptController,
            decoration: InputDecoration(labelText: _kind == 'tts' ? t('textToSpeak') : t('prompt'), border: const OutlineInputBorder()),
            maxLines: 3,
          ),
          const SizedBox(height: 12),
          if (_kind == 'image')
            SwitchListTile(
              title: Text(t('mobileFormat')),
              value: _mobileFormat,
              onChanged: (v) => setState(() { _mobileFormat = v; }),
            ),
          if (_kind == 'video')
            DropdownButtonFormField<String>(
              value: _resolution,
              decoration: InputDecoration(labelText: t('resolution'), border: const OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: '360p', child: Text('360p')),
                DropdownMenuItem(value: '720p', child: Text('720p')),
              ],
              onChanged: (v) => setState(() { _resolution = v!; }),
            ),
          if (_kind == 'tts' && _voices != null)
            DropdownButtonFormField<String>(
              value: _voice,
              decoration: InputDecoration(labelText: t('voice'), border: const OutlineInputBorder()),
              items: [
                ..._voices!.female.entries.map((e) => DropdownMenuItem(value: e.key, child: Text('${e.key} (${e.value})'))),
                ..._voices!.male.entries.map((e) => DropdownMenuItem(value: e.key, child: Text('${e.key} (${e.value})'))),
              ],
              onChanged: (v) => setState(() { _voice = v; }),
            ),
          if (_kind == 'music')
            DropdownButtonFormField<String>(
              value: _musicLength,
              decoration: InputDecoration(labelText: t('length'), border: const OutlineInputBorder()),
              items: [
                DropdownMenuItem(value: 'clip', child: Text(t('lengthClip'))),
                DropdownMenuItem(value: 'song', child: Text(t('lengthSong'))),
              ],
              onChanged: (v) => setState(() { _musicLength = v!; }),
            ),
          const SizedBox(height: 12),
          Card(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(Icons.info_outline),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _costs != null
                          ? '${t('generationCost')}: ${_costs!.forKind(_kind, resolution: _resolution, length: _musicLength)} ${t('credits')}'
                            '${_balance != null ? ' (${t('yourBalanceCredits')}: ${_balance!.balance})' : ''}'
                          : t('generationCostLoading'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _generate,
            child: _busy ? const CircularProgressIndicator() : Text(t('generate')),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          if (_lastResultUrl != null) ...[
            const SizedBox(height: 16),
            if (_kind == 'image') Image.network(_lastResultUrl!),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_kind != 'image')
                  OutlinedButton.icon(
                    onPressed: () => launchUrl(Uri.parse(_lastResultUrl!), mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.play_circle),
                    label: Text(t('openResult')),
                  ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => downloadGeneratedFile(context, _lastResultUrl!, _kind),
                  icon: const Icon(Icons.download),
                  label: Text(t('download')),
                ),
              ],
            ),
          ],
          if (_archive.isNotEmpty) ...[
            const Divider(height: 32),
            Text(t('archive'), style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            // Fixed to ~3 rows tall and independently scrollable, instead of appending every past
            // generation to this page and growing it taller each time.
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
        ],
      ),
    );
  }
}
