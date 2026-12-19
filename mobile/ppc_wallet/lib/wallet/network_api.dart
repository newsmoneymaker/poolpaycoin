import 'dart:convert';
import 'package:http/http.dart' as http;

const _baseUrl = 'https://ppc.pool-pay.com/wallet-api';

/// PoolPayCoin network stats -- shown in the wallet's own "network info" panel and used to
/// compute the mobile-mining earnings estimate (see mining/mining_screen.dart).
class NetworkInfo {
  final int height;
  final double difficulty;
  final double networkHashps;
  final double blockReward; // PPC
  final int blockTimeTargetSeconds;
  final double poolFeePercent;

  NetworkInfo({
    required this.height,
    required this.difficulty,
    required this.networkHashps,
    required this.blockReward,
    required this.blockTimeTargetSeconds,
    required this.poolFeePercent,
  });

  factory NetworkInfo.fromJson(Map<String, dynamic> j) => NetworkInfo(
    height: j['height'],
    difficulty: (j['difficulty'] as num).toDouble(),
    networkHashps: (j['networkHashps'] as num).toDouble(),
    blockReward: (j['blockReward'] as num).toDouble(),
    blockTimeTargetSeconds: j['blockTimeTargetSeconds'],
    poolFeePercent: (j['poolFeePercent'] as num).toDouble(),
  );

  /// Expected PPC/day for a given own hash rate (H/s), ignoring luck variance -- the miner's
  /// own contribution is negligible next to the whole network, so share ~= mine/network holds
  /// without needing to add it to the denominator.
  double estimatedPpcPerDay(double ownHashrate) {
    if (networkHashps <= 0) return 0;
    final share = ownHashrate / networkHashps;
    final blocksPerDay = 86400 / blockTimeTargetSeconds;
    return share * blocksPerDay * blockReward * (1 - poolFeePercent / 100);
  }
}

class NetworkApi {
  static Future<NetworkInfo> fetch() async {
    final res = await http.get(Uri.parse('$_baseUrl/network')).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw Exception('network info unavailable (${res.statusCode})');
    return NetworkInfo.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }
}

/// Formats a hash rate for display, picking H/s, kH/s or MH/s as appropriate.
String formatHashrate(double hs) {
  if (hs >= 1e6) return '${(hs / 1e6).toStringAsFixed(2)} MH/s';
  if (hs >= 1e3) return '${(hs / 1e3).toStringAsFixed(2)} kH/s';
  return '${hs.toStringAsFixed(1)} H/s';
}

/// `difficulty` is the expected RandomX hash count to find a block (same value and meaning as
/// ppc.pool-pay.com's own "Network difficulty" stat) -- a whole number, thousands-grouped for
/// readability, never a decimal fraction.
String formatDifficulty(double difficulty) {
  final intPart = difficulty.round().toString();
  return intPart.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ' ');
}
