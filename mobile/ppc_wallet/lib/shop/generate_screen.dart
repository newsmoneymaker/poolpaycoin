import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_locale.dart';
import '../l10n/lang_switcher.dart';
import 'archive_list_screen.dart';
import 'download_helper.dart';
import 'generate_api.dart';

const _transcribeExtensions = ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'flac', 'mp4', 'mov', 'mkv', 'avi', 'webm'];

const _archivePreviewCount = 3;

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
  String? _ttsFreeVoice = kTtsFreeVoices.first;
  bool _mobileFormat = false;
  int _upscaleFactor = 4;
  String _translateDir = 'ru-en'; // 'ru-en' | 'en-ru'
  bool _srtFormat = false; // transcribe only: export subtitles instead of plain text

  static const _imageOpExtensions = ['jpg', 'jpeg', 'png', 'webp'];

  CodeBalance? _balance;
  List<ArchiveItem> _archive = [];
  GenerateVoices? _voices;
  GenerateCosts? _costs;
  bool _busy = false;
  String? _lastResultUrl;
  String? _error;

  // transcribe/ocr: upload + background job, unlike the other kinds' one-shot request/response.
  String? _pickedFilePath;
  String? _pickedFileName;
  RemoteJobStatus? _jobStatus;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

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

  bool get _isJobKind => _kind == 'transcribe' || _kind == 'ocr';
  bool get _isImageOpKind => _kind == 'rembg' || _kind == 'upscale';
  bool get _isFilePickKind => _isJobKind || _isImageOpKind;

  Future<void> _generate() async {
    if (_isJobKind) return _uploadAndPoll();
    if (_isImageOpKind) return _uploadImageOp();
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
        voice: _kind == 'ttsFree' ? _ttsFreeVoice : _voice,
        length: _musicLength,
        from: _kind == 'translate' ? _translateDir.split('-').first : null,
        to: _kind == 'translate' ? _translateDir.split('-').last : null,
      );
      setState(() { _lastResultUrl = url; });
      await _checkCode(); // refresh balance + archive
    } catch (e) {
      setState(() { _error = e.toString(); });
    } finally {
      if (mounted) setState(() { _busy = false; });
    }
  }

  Future<void> _pickFile() async {
    final allowed = _kind == 'ocr'
        ? (_costs?.ocrFormats ?? ['pdf', 'djvu', 'jpg', 'jpeg', 'png'])
        : _isImageOpKind ? _imageOpExtensions : _transcribeExtensions;
    final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: allowed);
    final picked = result?.files.single;
    if (picked?.path == null) return;
    setState(() {
      _pickedFilePath = picked!.path;
      _pickedFileName = picked.name;
      _jobStatus = null;
      _lastResultUrl = null;
      _error = null;
    });
  }

  Future<void> _uploadAndPoll() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.isEmpty || _pickedFilePath == null) {
      setState(() { _error = t(_pickedFilePath == null ? 'pickFileFirst' : 'enterCodeAndPrompt'); });
      return;
    }
    final ext = _pickedFileName!.split('.').last.toLowerCase();
    setState(() { _busy = true; _error = null; _lastResultUrl = null; _jobStatus = null; });
    try {
      final upload = _kind == 'ocr'
          ? await GenerateApi.uploadOcr(code: code, filePath: _pickedFilePath!, ext: ext)
          : await GenerateApi.uploadTranscribe(code: code, filePath: _pickedFilePath!, ext: ext, format: _srtFormat ? 'srt' : null);
      await _pollJob(upload.jobId);
    } catch (e) {
      setState(() { _error = e.toString(); });
    } finally {
      if (mounted) setState(() { _busy = false; });
    }
  }

  // rembg/upscale: upload + immediate response, no job queue -- see RemoteImageOpResult.
  Future<void> _uploadImageOp() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.isEmpty || _pickedFilePath == null) {
      setState(() { _error = t(_pickedFilePath == null ? 'pickFileFirst' : 'enterCodeAndPrompt'); });
      return;
    }
    setState(() { _busy = true; _error = null; _lastResultUrl = null; });
    try {
      final result = _kind == 'rembg'
          ? await GenerateApi.uploadRembg(code: code, filePath: _pickedFilePath!)
          : await GenerateApi.uploadUpscale(code: code, filePath: _pickedFilePath!, scale: _upscaleFactor);
      setState(() { _lastResultUrl = result.url; });
      await _checkCode(); // refresh balance + archive
    } catch (e) {
      setState(() { _error = e.toString(); });
    } finally {
      if (mounted) setState(() { _busy = false; });
    }
  }

  Future<void> _pollJob(String jobId) async {
    while (!_disposed) {
      final status = _kind == 'ocr' ? await GenerateApi.ocrStatus(jobId) : await GenerateApi.transcribeStatus(jobId);
      if (_disposed) return;
      setState(() { _jobStatus = status; });
      if (status.isFinal) {
        if (status.status == 'done' && status.url != null) {
          setState(() { _lastResultUrl = fileUrl(status.url!); });
          await _checkCode(); // refresh balance + archive
        } else if (status.error != null) {
          setState(() { _error = status.error; });
        }
        return;
      }
      await Future.delayed(const Duration(seconds: 4));
    }
  }

  String _jobStatusText() {
    final s = _jobStatus!;
    switch (s.status) {
      case 'queued': return jobQueuedText(s.position ?? 0);
      case 'processing': return _kind == 'ocr' ? t('jobOcring') : t('jobTranscribing');
      case 'done': return '${t('jobDone')} (${s.cost} ${t('credits')})';
      case 'failed': return s.error ?? t('jobFailed');
      default: return s.status;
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
          // Horizontally scrollable, NOT SegmentedButton -- a single fixed row of segments
          // overflows once there are more than ~4-5 kinds on a phone-width screen (found
          // 2026-12-23, right before adding more free/self-hosted kinds on top of the existing
          // 6). A scrollable chip row absorbs any future addition without a layout fix each time.
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final entry in const [
                  ('image', 'tabImage'),
                  ('video', 'tabVideo'),
                  ('tts', 'tabTts'),
                  ('ttsFree', 'tabTtsFree'),
                  ('music', 'tabMusic'),
                  ('transcribe', 'tabTranscribe'),
                  ('ocr', 'tabOcr'),
                  ('rembg', 'tabRembg'),
                  ('upscale', 'tabUpscale'),
                  ('translate', 'tabTranslate'),
                  ('grammar', 'tabGrammar'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(t(entry.$2)),
                      selected: _kind == entry.$1,
                      onSelected: (_) => setState(() {
                        _kind = entry.$1;
                        _pickedFilePath = null; _pickedFileName = null; _jobStatus = null; _lastResultUrl = null; _error = null;
                      }),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_isFilePickKind) ...[
            OutlinedButton.icon(
              onPressed: _pickFile,
              icon: const Icon(Icons.attach_file),
              label: Text(_pickedFileName ?? t('pickFile')),
            ),
            const SizedBox(height: 8),
            if (_kind == 'transcribe' || _kind == 'ocr')
              Text(
                _kind == 'transcribe'
                    ? transcribeCostNote(_costs?.transcribePerMinute ?? 2, _costs?.transcribeMaxMinutes ?? 180)
                    : ocrCostNote(_costs?.ocrPerPage ?? 1, _costs?.ocrMaxPages ?? 200),
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
              ),
            if (_kind == 'transcribe')
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(t('optTranscribeSrt')),
                value: _srtFormat,
                onChanged: (v) => setState(() { _srtFormat = v ?? false; }),
              ),
          ] else
            TextField(
              controller: _promptController,
              decoration: InputDecoration(
                labelText: switch (_kind) {
                  'tts' || 'ttsFree' => t('textToSpeak'),
                  'translate' => t('textToTranslate'),
                  'grammar' => t('textToCheck'),
                  _ => t('prompt'),
                },
                border: const OutlineInputBorder(),
              ),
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
          if (_kind == 'ttsFree')
            DropdownButtonFormField<String>(
              value: _ttsFreeVoice,
              decoration: InputDecoration(labelText: t('voice'), border: const OutlineInputBorder()),
              items: [for (final v in kTtsFreeVoices) DropdownMenuItem(value: v, child: Text(v))],
              onChanged: (v) => setState(() { _ttsFreeVoice = v; }),
            ),
          if (_kind == 'upscale')
            DropdownButtonFormField<int>(
              value: _upscaleFactor,
              decoration: InputDecoration(labelText: t('optUpscaleFactorLabel'), border: const OutlineInputBorder()),
              items: [for (final f in kUpscaleFactors) DropdownMenuItem(value: f, child: Text('${f}x'))],
              onChanged: (v) => setState(() { _upscaleFactor = v!; }),
            ),
          if (_kind == 'translate')
            DropdownButtonFormField<String>(
              value: _translateDir,
              decoration: InputDecoration(labelText: t('optTranslateDirLabel'), border: const OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'ru-en', child: Text('RU -> EN')),
                DropdownMenuItem(value: 'en-ru', child: Text('EN -> RU')),
              ],
              onChanged: (v) => setState(() { _translateDir = v!; }),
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
          if (!_isJobKind)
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
          if (_isJobKind) ...[
            if (_jobStatus != null)
              Card(
                color: Theme.of(context).colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      if (!_jobStatus!.isFinal) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                      if (!_jobStatus!.isFinal) const SizedBox(width: 10),
                      Expanded(child: Text(_jobStatusText(), style: const TextStyle(fontWeight: FontWeight.bold))),
                    ],
                  ),
                ),
              ),
          ],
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
            if (_kind == 'image' || _isImageOpKind) Image.network(_lastResultUrl!),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_kind != 'image' && !_isImageOpKind)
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
            // Only a capped preview renders directly in this page's own scroll -- no nested
            // scrollable here to fight the page's own drag gesture. The rest is one tap away.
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
      ),
    );
  }
}
