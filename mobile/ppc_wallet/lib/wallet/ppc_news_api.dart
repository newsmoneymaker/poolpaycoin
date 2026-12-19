import 'dart:convert';
import 'package:http/http.dart' as http;

const _baseUrl = 'https://ppc.pool-pay.com/wallet-api';

class PpcNewsItem {
  final String? date;
  final String text;
  PpcNewsItem({required this.date, required this.text});

  factory PpcNewsItem.fromJson(Map<String, dynamic> j) => PpcNewsItem(
    date: j['date'] as String?,
    text: j['text'] as String,
  );
}

class PpcNewsApi {
  /// PoolPayCoin-only news, filtered server-side from pool-pay.com's own real changelog -- see
  /// ppc-wallet-api/news.js. Not the generic multi-coin pool-pay.com hub.
  static Future<List<PpcNewsItem>> fetch() async {
    final res = await http.get(Uri.parse('$_baseUrl/news')).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw Exception('news unavailable (${res.statusCode})');
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (data['items'] as List).map((e) => PpcNewsItem.fromJson(e as Map<String, dynamic>)).toList();
  }
}
