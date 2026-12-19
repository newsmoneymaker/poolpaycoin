import 'dart:convert';
import 'package:http/http.dart' as http;

const _baseUrl = 'https://ppc.pool-pay.com/buy-api';

class BuyRate {
  final double ppcUsd;
  final double solUsd;
  final double minUsd;
  final double maxUsd;
  BuyRate({required this.ppcUsd, required this.solUsd, required this.minUsd, required this.maxUsd});

  factory BuyRate.fromJson(Map<String, dynamic> j) => BuyRate(
    ppcUsd: (j['ppcUsd'] as num).toDouble(),
    solUsd: (j['solUsd'] as num).toDouble(),
    minUsd: (j['minUsd'] as num).toDouble(),
    maxUsd: (j['maxUsd'] as num).toDouble(),
  );
}

class BuyOrder {
  final String orderId;
  final String currency; // 'sol' | 'usdt'
  final num usdAmount;
  final num ppcAmount;
  final String address; // deposit address to pay to
  final num amount; // amount of currency to pay
  String status; // awaiting_payment | sending | fulfilled | error | expired
  String? ppcTxid;

  BuyOrder({
    required this.orderId, required this.currency, required this.usdAmount, required this.ppcAmount,
    required this.address, required this.amount, required this.status, this.ppcTxid,
  });

  factory BuyOrder.fromJson(Map<String, dynamic> j) => BuyOrder(
    orderId: j['orderId'],
    currency: j['currency'],
    usdAmount: j['usdAmount'],
    ppcAmount: j['ppcAmount'],
    address: j['address'],
    amount: j['amount'],
    status: j['status'],
    ppcTxid: j['ppcTxid'],
  );
}

class BuyPpcApi {
  static Future<BuyRate> fetchRate() async {
    final res = await http.get(Uri.parse('$_baseUrl/rate')).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw Exception('rate unavailable (${res.statusCode})');
    return BuyRate.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<BuyOrder> startOrder(double usdAmount, String currency, String ppcAddress) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/start'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'usdAmount': usdAmount, 'currency': currency, 'ppcAddress': ppcAddress}),
    ).timeout(const Duration(seconds: 20));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['message'] ?? 'order failed');
    return BuyOrder.fromJson(data);
  }

  static Future<BuyOrder> orderStatus(String orderId) async {
    final res = await http.get(Uri.parse('$_baseUrl/status?orderId=$orderId')).timeout(const Duration(seconds: 15));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'status check failed');
    return BuyOrder.fromJson(data);
  }
}
