import 'dart:convert';
import 'package:http/http.dart' as http;

const _catalogUrl = 'https://shop.pool-pay.com/nft_catalog.json';
const _baseUrl = 'https://shop.pool-pay.com/api';

/// One item of the 1554-piece "pool-pay.com Critters" collection (Solana, Metaplex Core).
/// `minted` here is a STATIC snapshot baked into the catalog file -- NftApi.fetchSold() gives
/// the live truth and must be overlaid on top, same two-source pattern the website itself uses
/// (`gallery_data.json`'s own `minted` field + a separate live `/api/items/sold` call).
class NftItem {
  final String key;
  final String name;
  final String img;
  final String category;
  final bool mintedAtSnapshot;

  NftItem({required this.key, required this.name, required this.img, required this.category, required this.mintedAtSnapshot});

  factory NftItem.fromJson(Map<String, dynamic> j) => NftItem(
    key: j['key'],
    name: j['name'],
    img: j['img'],
    category: j['cat'] ?? '',
    mintedAtSnapshot: j['minted'] == true,
  );
}

/// One row of "My account"'s NFT gallery -- a slimmer shape than [NftOrder] (no deposit
/// address/currency, just enough to show what was bought and whether it went through).
class MyNftOrder {
  final String orderId;
  final String key;
  final String itemName;
  final String? img;
  final String status;
  MyNftOrder({required this.orderId, required this.key, required this.itemName, this.img, required this.status});

  factory MyNftOrder.fromJson(Map<String, dynamic> j) => MyNftOrder(
    orderId: j['orderId'],
    key: j['key'],
    itemName: j['itemName'] ?? j['key'],
    img: j['img'],
    status: j['status'],
  );
}

class NftOrder {
  final String orderId;
  final String key;
  final String currency; // 'ppc' | 'sol'
  final String address; // deposit address to PAY to
  final num amount;
  String status; // awaiting_payment | awaiting_address | paid | confirming | minted | error | expired
  String? solAddress; // destination address the NFT will be sent to
  int? confirmations; // only set while status == 'confirming'
  int? confirmationsNeeded;

  NftOrder({
    required this.orderId, required this.key, required this.currency,
    required this.address, required this.amount, required this.status, this.solAddress,
    this.confirmations, this.confirmationsNeeded,
  });

  factory NftOrder.fromJson(Map<String, dynamic> j) => NftOrder(
    orderId: j['orderId'],
    key: j['key'],
    currency: j['currency'],
    address: j['address'],
    amount: j['amount'],
    status: j['status'],
    solAddress: j['solAddress'],
    confirmations: j['confirmations'] as int?,
    confirmationsNeeded: j['confirmationsNeeded'] as int?,
  );
}

class NftApi {
  static List<NftItem>? _catalogCache;

  static Future<List<NftItem>> fetchCatalog() async {
    if (_catalogCache != null) return _catalogCache!;
    final res = await http.get(Uri.parse(_catalogUrl)).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw Exception('catalog unavailable (${res.statusCode})');
    final data = jsonDecode(res.body) as List;
    _catalogCache = data.map((j) => NftItem.fromJson(j as Map<String, dynamic>)).toList();
    return _catalogCache!;
  }

  static Future<Set<String>> fetchSold() async {
    final res = await http.get(Uri.parse('$_baseUrl/items/sold')).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw Exception('sold-list unavailable (${res.statusCode})');
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return Set<String>.from(data['sold'] as List);
  }

  static Future<NftOrder> startOrder(String key, String currency, String buyerAddress) async {
    final path = currency == 'ppc' ? '/ppc/start' : '/sol/start';
    final res = await http.post(
      Uri.parse('$_baseUrl$path'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'key': key, 'buyerAddress': buyerAddress}),
    ).timeout(const Duration(seconds: 20));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['message'] ?? 'order failed');
    return NftOrder.fromJson(data);
  }

  /// Every NFT this wallet has ever bought (paid or still pending), for the "My account" screen's
  /// gallery -- the per-order deposit address is one-time/unique, so this is keyed on the wallet's
  /// own address (buyerAddress), not the order's address field.
  static Future<List<MyNftOrder>> ordersByBuyer(String address) async {
    final res = await http.get(Uri.parse('$_baseUrl/orders_by_buyer?address=$address')).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (data['orders'] as List).map((j) => MyNftOrder.fromJson(j as Map<String, dynamic>)).toList();
  }

  static Future<NftOrder> setDestinationAddress(String orderId, String currency, String solAddress) async {
    final path = currency == 'ppc' ? '/ppc/address' : '/sol/address';
    final bodyKey = currency == 'ppc' ? 'solAddress' : 'destAddress';
    final res = await http.post(
      Uri.parse('$_baseUrl$path'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'orderId': orderId, bodyKey: solAddress}),
    ).timeout(const Duration(seconds: 20));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['message'] ?? 'could not save address');
    return NftOrder.fromJson(data);
  }

  static Future<NftOrder> orderStatus(String orderId, String currency) async {
    final path = currency == 'ppc' ? '/ppc/status' : '/sol/status';
    final res = await http.get(Uri.parse('$_baseUrl$path?orderId=$orderId')).timeout(const Duration(seconds: 15));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'status check failed');
    return NftOrder.fromJson(data);
  }
}
