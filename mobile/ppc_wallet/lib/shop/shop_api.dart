import 'dart:convert';
import 'package:http/http.dart' as http;

const _baseUrl = 'https://shop.pool-pay.com/genapi';

class ShopTier {
  final int credits;
  final double discount;
  final num ppc;
  final num sol;
  final String usd;
  ShopTier({required this.credits, required this.discount, required this.ppc, required this.sol, required this.usd});

  factory ShopTier.fromJson(Map<String, dynamic> j) => ShopTier(
    credits: j['credits'],
    discount: (j['discount'] as num).toDouble(),
    ppc: j['ppc'],
    sol: j['sol'],
    usd: j['usd'],
  );
}

class ShopOrder {
  final String orderId;
  final int credits;
  final String currency; // 'ppc' | 'sol'
  final String address;
  final num amount;
  String status; // awaiting_payment | confirming | awaiting_topup | fulfilled | expired
  String? code;
  int? confirmations; // only set while status == 'confirming'
  int? confirmationsNeeded;

  ShopOrder({
    required this.orderId,
    required this.credits,
    required this.currency,
    required this.address,
    required this.amount,
    required this.status,
    this.code,
    this.confirmations,
    this.confirmationsNeeded,
  });

  factory ShopOrder.fromJson(Map<String, dynamic> j) => ShopOrder(
    orderId: j['orderId'],
    credits: j['credits'],
    currency: j['currency'],
    address: j['address'],
    amount: j['amount'],
    status: j['status'],
    code: j['code'],
    confirmations: j['confirmations'] as int?,
    confirmationsNeeded: j['confirmationsNeeded'] as int?,
  );
}

class ShopApi {
  static Future<List<ShopTier>> fetchTiers() async {
    final res = await http.get(Uri.parse('$_baseUrl/packages')).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw Exception('shop unavailable (${res.statusCode})');
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (data['tiers'] as List).map((t) => ShopTier.fromJson(t)).toList();
  }

  static Future<ShopOrder> startOrder(int credits, String currency, {String? buyerAddress}) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/order/start'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'credits': credits,
        'currency': currency,
        if (buyerAddress != null) 'buyerAddress': buyerAddress,
      }),
    ).timeout(const Duration(seconds: 20));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['message'] ?? 'order failed');
    return ShopOrder.fromJson(data);
  }

  /// This wallet's standing credit balance, if it has ever bought any -- the app's own PPC
  /// address doubles as a "login" (see order/start's buyerAddress) so credits accumulate here
  /// without the buyer ever having to copy/paste a redemption code.
  static Future<WalletBalance> walletBalance(String address) async {
    final res = await http.get(Uri.parse('$_baseUrl/wallet/balance?address=${Uri.encodeComponent(address)}'))
        .timeout(const Duration(seconds: 15));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'balance check failed');
    return WalletBalance(code: data['code'], balance: data['balance'] ?? 0);
  }

  static Future<ShopOrder> orderStatus(String orderId) async {
    final res = await http.get(Uri.parse('$_baseUrl/order/status?orderId=$orderId')).timeout(const Duration(seconds: 15));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'status check failed');
    return ShopOrder.fromJson(data);
  }
}

class WalletBalance {
  final String? code;
  final int balance;
  WalletBalance({required this.code, required this.balance});
}
