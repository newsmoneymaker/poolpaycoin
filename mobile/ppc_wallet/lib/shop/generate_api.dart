import 'dart:convert';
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
  ArchiveItem({required this.kind, required this.prompt, required this.url, required this.at});

  factory ArchiveItem.fromJson(Map<String, dynamic> j) => ArchiveItem(
    kind: j['kind'] ?? '',
    prompt: j['prompt'] ?? '',
    url: j['url'] ?? '',
    at: DateTime.fromMillisecondsSinceEpoch(j['at'] ?? 0),
  );
}

class GenerateVoices {
  final Map<String, String> female;
  final Map<String, String> male;
  GenerateVoices({required this.female, required this.male});
}

/// Credit cost per generation, straight from packages.json's own costs object -- image/tts are
/// a flat number of credits, video/music vary by the resolution/length the user picks.
class GenerateCosts {
  final int image;
  final int tts;
  final Map<String, int> video; // '360p' | '720p' -> credits
  final Map<String, int> music; // 'clip' | 'song' -> credits
  GenerateCosts({required this.image, required this.tts, required this.video, required this.music});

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

  factory GenerateCosts.fromJson(Map<String, dynamic> j) => GenerateCosts(
    image: j['image'] as int,
    tts: j['tts'] as int,
    video: _intEntries(j['video'] as Map),
    music: _intEntries(j['music'] as Map),
  );

  int forKind(String kind, {String? resolution, String? length}) {
    switch (kind) {
      case 'image': return image;
      case 'tts': return tts;
      case 'video': return video[resolution] ?? video.values.first;
      case 'music': return music[length] ?? music.values.first;
      default: return 0;
    }
  }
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
    required String kind, // image | video | tts | music
    required String code,
    required String prompt,
    bool mobileFormat = false,
    String? resolution, // video: 360p | 720p
    String? voice, // tts
    String? length, // music: clip | song
  }) async {
    final body = <String, dynamic>{'code': code, 'prompt': prompt, 'text': prompt};
    if (kind == 'image') body['mobileFormat'] = mobileFormat;
    if (kind == 'video' && resolution != null) body['resolution'] = resolution;
    if (kind == 'tts' && voice != null) body['voice'] = voice;
    if (kind == 'music' && length != null) body['length'] = length;

    final res = await http.post(
      Uri.parse('$_baseUrl/generate/$kind'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    ).timeout(const Duration(seconds: 120));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['message'] ?? data['error'] ?? 'generation failed');
    return fileUrl(data['result']['url'] as String);
  }
}
