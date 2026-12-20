import 'dart:convert';
import 'package:http/http.dart' as http;

const _baseUrl = 'https://ppc.pool-pay.com/wallet-api';

class Utxo {
  final String txid;
  final int vout;
  final BigInt amountAtomic; // in the smallest unit (1 PPC = 100,000,000)
  final int? height;

  Utxo({required this.txid, required this.vout, required this.amountAtomic, this.height});
}

/// Converts a decimal coin amount (as returned by the node's own JSON-RPC,
/// e.g. 1.23456789) to the integer atomic unit, via string parsing so float
/// rounding never silently loses or gains a satoshi-equivalent.
BigInt coinToAtomic(num amount) {
  final s = amount.toStringAsFixed(8);
  final parts = s.split('.');
  final whole = BigInt.parse(parts[0]);
  final frac = BigInt.parse(parts[1]);
  return whole * BigInt.from(100000000) + frac;
}

String atomicToCoin(BigInt atomic) {
  final whole = atomic ~/ BigInt.from(100000000);
  final frac = (atomic % BigInt.from(100000000)).toString().padLeft(8, '0');
  return '$whole.$frac';
}

/// Same value as [atomicToCoin], but for display: trims the trailing zeros that otherwise pad
/// every amount out to a fixed 8 decimal places (so "500.00000000" shows as "500", while a real
/// fractional amount like a 0.00034137 network fee still shows in full).
String formatCoinAmount(BigInt atomic) {
  var s = atomicToCoin(atomic);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

/// Like [formatCoinAmount], but caps the fractional part at 4 digits for the big headline
/// balance figure (truncated, not rounded, so this never displays more than the real balance).
/// Other amounts (fees, send confirmations, history rows) keep full precision via
/// [formatCoinAmount] -- only the main balance readout is this short.
String formatCoinAmountShort(BigInt atomic) {
  var s = atomicToCoin(atomic);
  final dot = s.indexOf('.');
  if (dot != -1 && s.length > dot + 5) {
    s = s.substring(0, dot + 5);
  }
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

class WalletApi {
  static Future<({BigInt balance, List<Utxo> utxos, int tipHeight})> fetchUtxos(String address) async {
    final res = await http.get(Uri.parse('$_baseUrl/utxos?address=$address')).timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) throw Exception('utxo lookup failed (${res.statusCode}): ${res.body}');
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final utxos = (data['utxos'] as List).map((u) => Utxo(
      txid: u['txid'],
      vout: u['vout'],
      amountAtomic: coinToAtomic((u['amount'] as num)),
      height: u['height'],
    )).toList();
    return (
      balance: coinToAtomic((data['balance'] as num)),
      utxos: utxos,
      tipHeight: data['tipHeight'] as int,
    );
  }

  /// Fee rate per kvB, in atomic units.
  static Future<BigInt> fetchFeeRatePerKb() async {
    final res = await http.get(Uri.parse('$_baseUrl/fee')).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw Exception('fee lookup failed: ${res.body}');
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return coinToAtomic((data['feeRatePerKb'] as num));
  }

  static Future<String> broadcast(String rawTxHex) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/broadcast'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'rawtx': rawTxHex}),
    ).timeout(const Duration(seconds: 30));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'broadcast failed');
    return data['txid'] as String;
  }
}
