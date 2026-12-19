import 'dart:convert';
import 'package:http/http.dart' as http;

/// Per-wallet minimum payout threshold, backed by the pool's own existing (if long-unused)
/// get/set_miner_payout_level API -- paymentProcessor.js already honors this per-address Redis
/// value, it just had no UI anywhere until now.
class MinPayoutApi {
  static const _base = 'https://ppc.pool-pay.com/wallet-api/minpayout';

  static Future<double> fetch(String address) async {
    final uri = Uri.parse('$_base?address=${Uri.encodeQueryComponent(address)}');
    final res = await http.get(uri);
    if (res.statusCode != 200) throw Exception('minpayout fetch failed: HTTP ${res.statusCode}');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final level = body['level'];
    if (level is num) return level.toDouble();
    throw Exception(body['status']?.toString() ?? 'bad response');
  }

  /// Returns null on success, or a human-readable error message from the pool (e.g. the address
  /// hasn't been seen mining from this network yet, or the value is below the pool's floor).
  static Future<String?> set(String address, double level) async {
    final res = await http.post(
      Uri.parse(_base),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'address': address, 'level': level}),
    );
    if (res.statusCode != 200) return 'HTTP ${res.statusCode}';
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final status = body['status']?.toString();
    return status == 'done' ? null : (status ?? 'unknown error');
  }
}
