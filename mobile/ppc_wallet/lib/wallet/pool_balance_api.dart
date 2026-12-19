import 'dart:convert';
import 'package:http/http.dart' as http;

/// What the mining pool owes this address (mature, waiting to cross the payout threshold) and
/// what it has already paid out historically. A block's coinbase reward only becomes spendable
/// -- and only then gets credited into `balance` -- once it has COINBASE_MATURITY (100)
/// confirmations, so a freshly-found block's reward is invisible here for a while; that's
/// expected, not a bug (see the mining screen's own explanatory note).
class PoolBalance {
  final BigInt balance; // atomic units, mature + unpaid
  final BigInt paid; // atomic units, lifetime total paid out
  // A rough, non-binding ESTIMATE of this address's share of currently immature (<100
  // confirmations) blocks -- computed from each block's own frozen round-score snapshot and the
  // chain's fixed subsidy, not the wallet's exact (fee-inclusive) coinbase amount. Moves well
  // before `balance` does; never actually paid from this number itself.
  final BigInt pendingEstimate;
  PoolBalance({required this.balance, required this.paid, required this.pendingEstimate});

  factory PoolBalance.fromJson(Map<String, dynamic> j) => PoolBalance(
    balance: BigInt.from((j['balance'] as num?)?.toInt() ?? 0),
    paid: BigInt.from((j['paid'] as num?)?.toInt() ?? 0),
    pendingEstimate: BigInt.from((j['pendingEstimate'] as num?)?.toInt() ?? 0),
  );
}

class PoolBalanceApi {
  static const _base = 'https://ppc.pool-pay.com/wallet-api/poolbalance';

  static Future<PoolBalance> fetch(String address) async {
    final uri = Uri.parse('$_base?address=${Uri.encodeQueryComponent(address)}');
    final res = await http.get(uri).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw Exception('poolbalance fetch failed: HTTP ${res.statusCode}');
    return PoolBalance.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }
}
