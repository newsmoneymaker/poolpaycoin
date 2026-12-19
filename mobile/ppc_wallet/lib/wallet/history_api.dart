import 'dart:convert';
import 'package:http/http.dart' as http;

const _baseUrl = 'https://ppc.pool-pay.com/wallet-api';

class HistoryEntry {
  final String txid;
  final String direction; // 'in' | 'out'
  final num amount;
  final String? counterpartyAddress;
  final int height;
  final DateTime time;
  final String label; // 'pool_payout' | 'received' | 'sent'

  HistoryEntry({
    required this.txid, required this.direction, required this.amount,
    required this.counterpartyAddress, required this.height, required this.time, required this.label,
  });

  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
    txid: j['txid'],
    direction: j['direction'],
    amount: j['amount'],
    counterpartyAddress: j['counterpartyAddress'],
    height: j['height'],
    time: DateTime.fromMillisecondsSinceEpoch((j['time'] as int) * 1000),
    label: j['label'],
  );
}

class HistoryApi {
  static Future<List<HistoryEntry>> fetch(String address, {int limit = 50}) async {
    final res = await http.get(Uri.parse('$_baseUrl/history?address=$address&limit=$limit')).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw Exception('history unavailable (${res.statusCode})');
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (data['items'] as List).map((j) => HistoryEntry.fromJson(j as Map<String, dynamic>)).toList();
  }
}
