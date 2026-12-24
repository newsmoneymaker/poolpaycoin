import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

const _baseUrl = 'https://shop.pool-pay.com/genapi';

/// Rewrites the server's own `/api/files/...` paths (it doesn't know it's
/// reverse-proxied under /genapi) to a real, fetchable URL.
String fileUrl(String u) => u.startsWith('/api/') ? '$_baseUrl${u.substring(4)}' : u;

class CodeBalance {
  final String code;
  final int balance;
  CodeBalance({required this.code, required this.balance});
}

class ArchiveItem {
  final String kind;
  final String prompt;
  final String url;
  final DateTime at;
  // Only transcribe/ocr set these (server's archive history entry carries whichever is relevant
  // to that kind -- see spendCredits() calls in gen-shop's server.cjs); null for image/video/tts/music.
  final int? durationSec;
  final int? pageCount;
  ArchiveItem({required this.kind, required this.prompt, required this.url, required this.at, this.durationSec, this.pageCount});

  factory ArchiveItem.fromJson(Map<String, dynamic> j) => ArchiveItem(
    kind: j['kind'] ?? '',
    prompt: j['prompt'] ?? '',
    url: j['url'] ?? '',
    at: DateTime.fromMillisecondsSinceEpoch(j['at'] ?? 0),
    durationSec: j['durationSec'] as int?,
    pageCount: j['pageCount'] as int?,
  );
}

class GenerateVoices {
  final Map<String, String> female;
  final Map<String, String> male;
  GenerateVoices({required this.female, required this.male});
}

/// Silero (self-hosted, free) TTS voices -- unlike [GenerateVoices] these aren't fetched from
/// /packages (that endpoint only lists the paid Gemini voices), they're a fixed list hardcoded
/// server-side too (gen-shop's own TTS_FREE_VOICES in server.cjs) -- kept in sync by hand.
const kTtsFreeVoices = ['aidar', 'baya', 'kseniya', 'xenia', 'eugene', 'random'];

const kUpscaleFactors = [2, 3, 4];

/// Credit cost per generation, straight from packages.json's own costs object -- image/tts are
/// a flat number of credits, video/music vary by the resolution/length the user picks.
class GenerateCosts {
  final int image;
  final int tts;
  final Map<String, int> video; // '360p' | '720p' -> credits
  final Map<String, int> music; // 'clip' | 'song' -> credits
  final int transcribePerMinute;
  final int transcribeMaxMinutes;
  final int ocrPerPage;
  final int ocrMaxPages;
  final List<String> ocrFormats;
  final int ttsFree;
  final int rembg;
  final int upscale;
  final int translate;
  final int grammar;
  GenerateCosts({
    required this.image, required this.tts, required this.video, required this.music,
    required this.transcribePerMinute, required this.transcribeMaxMinutes,
    required this.ocrPerPage, required this.ocrMaxPages, required this.ocrFormats,
    required this.ttsFree, required this.rembg, required this.upscale,
    required this.translate, required this.grammar,
  });

  // The server's video/music sub-objects carry a non-numeric "_note" documentation field right
  // alongside the real per-resolution/per-length costs (e.g. {"_note": "...", "360p": 56, ...}) --
  // a blind Map<String, int>.from(...) throws the instant it hits that string value, which is
  // exactly why the cost line used to get stuck on "Loading cost..." forever (the error was
  // swallowed by the retry's own catchError). Only keep entries that are actually numbers.
  static Map<String, int> _intEntries(Map j) {
    final out = <String, int>{};
    j.forEach((k, v) { if (v is int) out[k.toString()] = v; });
    return out;
  }

  factory GenerateCosts.fromJson(Map<String, dynamic> j) {
    final transcribe = j['transcribe'] as Map? ?? {};
    final ocr = j['ocr'] as Map? ?? {};
    return GenerateCosts(
      image: j['image'] as int,
      tts: j['tts'] as int,
      video: _intEntries(j['video'] as Map),
      music: _intEntries(j['music'] as Map),
      transcribePerMinute: transcribe['perMinute'] as int? ?? 2,
      transcribeMaxMinutes: transcribe['maxMinutes'] as int? ?? 180,
      ocrPerPage: ocr['perPage'] as int? ?? 1,
      ocrMaxPages: ocr['maxPages'] as int? ?? 200,
      ocrFormats: (ocr['formats'] as List?)?.map((e) => e.toString()).toList() ?? ['pdf', 'djvu', 'jpg', 'jpeg', 'png'],
      ttsFree: j['ttsFree'] as int? ?? 1,
      rembg: j['rembg'] as int? ?? 1,
      upscale: j['upscale'] as int? ?? 1,
      translate: j['translate'] as int? ?? 1,
      grammar: j['grammar'] as int? ?? 1,
    );
  }

  int forKind(String kind, {String? resolution, String? length}) {
    switch (kind) {
      case 'image': return image;
      case 'tts': return tts;
      case 'video': return video[resolution] ?? video.values.first;
      case 'music': return music[length] ?? music.values.first;
      case 'ttsFree': return ttsFree;
      case 'rembg': return rembg;
      case 'upscale': return upscale;
      case 'translate': return translate;
      case 'grammar': return grammar;
      default: return 0;
    }
  }
}

/// transcribe/ocr job state, as returned by their own /api/{transcribe,ocr}/status.
class RemoteJobStatus {
  final String status; // queued | processing | done | failed
  final int? durationSec; // transcribe only
  final int? pageCount; // ocr only
  final int cost;
  final String? url;
  final String? error;
  final int? position; // queued only
  RemoteJobStatus({required this.status, this.durationSec, this.pageCount, required this.cost, this.url, this.error, this.position});

  factory RemoteJobStatus.fromJson(Map<String, dynamic> j) => RemoteJobStatus(
    status: j['status'] ?? 'failed',
    durationSec: j['durationSec'] as int?,
    pageCount: j['pageCount'] as int?,
    cost: j['cost'] as int? ?? 0,
    url: j['url'] as String?,
    error: j['error'] as String?,
    position: j['position'] as int?,
  );

  bool get isFinal => status == 'done' || status == 'failed';
}

class RemoteUploadResult {
  final String jobId;
  final int cost;
  final int balance;
  RemoteUploadResult({required this.jobId, required this.cost, required this.balance});
}

/// rembg/upscale upload result -- unlike transcribe/ocr these run in a few seconds on srv6's
/// idle CPU, so the server answers the upload request directly with the finished file instead of
/// a jobId to poll.
class RemoteImageOpResult {
  final String url;
  final int balance;
  RemoteImageOpResult({required this.url, required this.balance});
}

class GenerateApi {
  static Future<CodeBalance> codeBalance(String code) async {
    final res = await http.get(Uri.parse('$_baseUrl/code/balance?code=${Uri.encodeComponent(code)}'))
        .timeout(const Duration(seconds: 15));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'code not found');
    return CodeBalance(code: data['code'], balance: data['balance']);
  }

  static Future<List<ArchiveItem>> archive(String code) async {
    final res = await http.get(Uri.parse('$_baseUrl/code/archive?code=${Uri.encodeComponent(code)}'))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (data['items'] as List).map((i) => ArchiveItem.fromJson(i)).toList();
  }

  static Future<GenerateVoices> fetchVoices() async {
    final res = await http.get(Uri.parse('$_baseUrl/packages')).timeout(const Duration(seconds: 15));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final voices = data['voices'] as Map<String, dynamic>;
    return GenerateVoices(
      female: Map<String, String>.from(voices['female']),
      male: Map<String, String>.from(voices['male']),
    );
  }

  /// The one standing AI-generation code tied to this wallet address (every purchase from the
  /// same wallet tops up the same code -- see gen-shop's creditWallet()). Null if this wallet has
  /// never bought credits.
  static Future<String?> codeForWallet(String address) async {
    final res = await http.get(Uri.parse('$_baseUrl/code_for_wallet?address=$address')).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return data['code'] as String?;
  }

  static Future<GenerateCosts> fetchCosts() async {
    final res = await http.get(Uri.parse('$_baseUrl/packages')).timeout(const Duration(seconds: 15));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return GenerateCosts.fromJson(data['costs'] as Map<String, dynamic>);
  }

  /// Returns the fetchable URL of the generated file. Throws with the
  /// server's own message on failure (insufficient balance, cooldown, daily
  /// cap, not-live, bad input, ...).
  static Future<String> generate({
    required String kind, // image | video | tts | ttsFree | music | translate | grammar
    required String code,
    required String prompt,
    bool mobileFormat = false,
    String? resolution, // video: 360p | 720p
    String? voice, // tts | ttsFree
    String? length, // music: clip | song
    String? from, // translate
    String? to, // translate
  }) async {
    final body = <String, dynamic>{'code': code, 'prompt': prompt, 'text': prompt};
    if (kind == 'image') body['mobileFormat'] = mobileFormat;
    if (kind == 'video' && resolution != null) body['resolution'] = resolution;
    if ((kind == 'tts' || kind == 'ttsFree') && voice != null) body['voice'] = voice;
    if (kind == 'music' && length != null) body['length'] = length;
    if (kind == 'translate') { body['from'] = from; body['to'] = to; }

    final res = await http.post(
      Uri.parse('$_baseUrl/generate/$kind'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    ).timeout(const Duration(seconds: 120));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['message'] ?? data['error'] ?? 'generation failed');
    return fileUrl(data['result']['url'] as String);
  }

  // transcribe/ocr send the raw file bytes as the request body (NOT multipart/JSON, matching
  // shop.pool-pay.com's own web frontend) -- streamed from disk via http.StreamedRequest instead
  // of reading the whole file into memory first, since transcribe allows files up to 500MB.
  static Future<RemoteUploadResult> _uploadFile({
    required String endpoint, // 'transcribe' | 'ocr'
    required String code,
    required String filePath,
    required String ext,
    String? format, // transcribe only: 'srt' for subtitles instead of the plain-text default
  }) async {
    final file = File(filePath);
    final length = await file.length();
    var qs = 'code=${Uri.encodeComponent(code)}&ext=${Uri.encodeComponent(ext)}';
    if (format != null) qs += '&format=${Uri.encodeComponent(format)}';
    final uri = Uri.parse('$_baseUrl/$endpoint/upload?$qs');
    final request = http.StreamedRequest('POST', uri);
    request.contentLength = length;
    unawaited(file.openRead().pipe(request.sink).catchError((_) {}));
    final streamedRes = await request.send().timeout(const Duration(minutes: 10));
    final res = await http.Response.fromStream(streamedRes);
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['message'] ?? data['error'] ?? 'upload failed');
    return RemoteUploadResult(jobId: data['jobId'] as String, cost: data['cost'] as int, balance: data['balance'] as int);
  }

  static Future<RemoteUploadResult> uploadTranscribe({required String code, required String filePath, required String ext, String? format}) =>
      _uploadFile(endpoint: 'transcribe', code: code, filePath: filePath, ext: ext, format: format);

  static Future<RemoteUploadResult> uploadOcr({required String code, required String filePath, required String ext}) =>
      _uploadFile(endpoint: 'ocr', code: code, filePath: filePath, ext: ext);

  // rembg/upscale take the raw image bytes as the request body too, but buffered in memory
  // (matching gen-shop's own readRawBody, not streamed to disk) -- both cap uploads at 15MB,
  // small enough that reading the whole file first is simpler than transcribe/ocr's streaming.
  static Future<RemoteImageOpResult> uploadRembg({required String code, required String filePath}) async {
    final bytes = await File(filePath).readAsBytes();
    final uri = Uri.parse('$_baseUrl/rembg/upload?code=${Uri.encodeComponent(code)}');
    final res = await http.post(uri, body: bytes).timeout(const Duration(seconds: 60));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['message'] ?? data['error'] ?? 'rembg failed');
    return RemoteImageOpResult(url: fileUrl(data['url'] as String), balance: data['balance'] as int);
  }

  static Future<RemoteImageOpResult> uploadUpscale({required String code, required String filePath, required int scale}) async {
    final bytes = await File(filePath).readAsBytes();
    final uri = Uri.parse('$_baseUrl/upscale/upload?code=${Uri.encodeComponent(code)}&scale=$scale');
    final res = await http.post(uri, body: bytes).timeout(const Duration(seconds: 60));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['message'] ?? data['error'] ?? 'upscale failed');
    return RemoteImageOpResult(url: fileUrl(data['url'] as String), balance: data['balance'] as int);
  }

  static Future<RemoteJobStatus> transcribeStatus(String jobId) async {
    final res = await http.get(Uri.parse('$_baseUrl/transcribe/status?jobId=$jobId')).timeout(const Duration(seconds: 15));
    return RemoteJobStatus.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<RemoteJobStatus> ocrStatus(String jobId) async {
    final res = await http.get(Uri.parse('$_baseUrl/ocr/status?jobId=$jobId')).timeout(const Duration(seconds: 15));
    return RemoteJobStatus.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }
}
