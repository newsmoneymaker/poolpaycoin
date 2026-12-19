import 'dart:convert';
import 'package:http/http.dart' as http;

const _baseUrl = 'https://shop.pool-pay.com/account/api';

class AccountMe {
  final String email;
  final bool subscriptionActive;
  final DateTime? subscriptionExpiresAt;
  AccountMe({required this.email, required this.subscriptionActive, this.subscriptionExpiresAt});

  factory AccountMe.fromJson(Map<String, dynamic> j) {
    final sub = j['subscription'] as Map<String, dynamic>?;
    return AccountMe(
      email: j['email'],
      subscriptionActive: sub != null && sub['active'] == true,
      subscriptionExpiresAt: (sub != null && sub['expiresAt'] != null)
          ? DateTime.parse(sub['expiresAt'] as String)
          : null,
    );
  }
}

class SubscriptionTier {
  final String id;
  final String labelRu;
  final String labelEn;
  final int discountPct;
  final num ppc;
  final num sol;
  final String usd;
  SubscriptionTier({
    required this.id, required this.labelRu, required this.labelEn,
    required this.discountPct, required this.ppc, required this.sol, required this.usd,
  });

  factory SubscriptionTier.fromJson(Map<String, dynamic> j) => SubscriptionTier(
    id: j['id'],
    labelRu: j['label_ru'],
    labelEn: j['label_en'],
    discountPct: j['discount_pct'],
    ppc: j['ppc'],
    sol: j['sol'],
    usd: j['usd'],
  );
}

class SubscriptionOrder {
  final String orderId;
  final String currency;
  final String address;
  final num amount;
  String status;
  num received;
  int? confirmations; // only set while status == 'confirming'
  int? confirmationsNeeded;
  SubscriptionOrder({
    required this.orderId, required this.currency, required this.address,
    required this.amount, required this.status, required this.received,
    this.confirmations, this.confirmationsNeeded,
  });

  factory SubscriptionOrder.fromJson(Map<String, dynamic> j) => SubscriptionOrder(
    orderId: j['orderId'],
    currency: j['currency'],
    address: j['address'],
    amount: j['amount'],
    status: j['status'],
    received: (j['received'] ?? 0) as num,
    confirmations: j['confirmations'] as int?,
    confirmationsNeeded: j['confirmationsNeeded'] as int?,
  );
}

/// Minimal cookie-aware client for the shared pool-pay.com account service
/// (express-session cookie, same backend shop.pool-pay.com/subscription.html
/// already uses in the browser). The cookie is kept in memory only -- logging
/// out of the app (killing the process) requires logging in again, which is
/// an acceptable v1 tradeoff since this account holds no funds, only the
/// subscription state.
class AccountApi {
  static String? _cookie;

  static bool get isLoggedIn => _cookie != null;

  static void _captureCookie(http.Response res) {
    final setCookie = res.headers['set-cookie'];
    if (setCookie == null) return;
    // Keep only the name=value pairs (before the first ';' of each Set-Cookie header).
    _cookie = setCookie.split(',').map((c) => c.split(';').first.trim()).join('; ');
  }

  static Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (_cookie != null) 'Cookie': _cookie!,
  };

  static Future<void> login(String email, String password) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/login'),
      headers: _headers,
      body: jsonEncode({'email': email, 'password': password}),
    ).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw Exception('Wrong email or password');
    _captureCookie(res);
  }

  static void logout() { _cookie = null; }

  static Future<AccountMe?> me() async {
    if (_cookie == null) return null;
    final res = await http.get(Uri.parse('$_baseUrl/me'), headers: _headers).timeout(const Duration(seconds: 15));
    if (res.statusCode == 401) return null;
    if (res.statusCode != 200) throw Exception('account lookup failed (${res.statusCode})');
    return AccountMe.fromJson(jsonDecode(res.body));
  }

  static Future<List<SubscriptionTier>> subscriptionPricing() async {
    final res = await http.get(Uri.parse('$_baseUrl/subscription/pricing')).timeout(const Duration(seconds: 15));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (data['tiers'] as List).map((t) => SubscriptionTier.fromJson(t)).toList();
  }

  static Future<SubscriptionOrder> startSubscriptionOrder(String tierId, String currency) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/subscription/order'),
      headers: _headers,
      body: jsonEncode({'tierId': tierId, 'currency': currency}),
    ).timeout(const Duration(seconds: 20));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'order failed');
    return SubscriptionOrder.fromJson(data);
  }

  static Future<SubscriptionOrder> subscriptionOrderStatus(String orderId) async {
    final res = await http.get(Uri.parse('$_baseUrl/subscription/order/$orderId'), headers: _headers)
        .timeout(const Duration(seconds: 15));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'status check failed');
    return SubscriptionOrder.fromJson(data);
  }
}
