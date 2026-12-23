import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _installIdKey = 'ppc_wallet_install_id';

/// Anonymous "is anyone using this app" ping -- a random id generated once on this device,
/// never tied to the wallet's address/keys. Sent once per app launch so the admin panel can
/// show rough install/active counts. See about_screen.dart's privacy text for the user-facing
/// disclosure of this.
Future<void> pingUsageStats() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    var installId = prefs.getString(_installIdKey);
    if (installId == null) {
      final rand = Random.secure();
      installId = List.generate(32, (_) => rand.nextInt(16).toRadixString(16)).join();
      await prefs.setString(_installIdKey, installId);
    }
    final packageInfo = await PackageInfo.fromPlatform();
    await http.post(
      Uri.parse('https://ppc.pool-pay.com/wallet-api/stats/ping'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'installId': installId,
        'platform': defaultTargetPlatform.name,
        'appVersion': '${packageInfo.version}+${packageInfo.buildNumber}',
      }),
    ).timeout(const Duration(seconds: 10));
  } catch (_) {
    // Best-effort only -- never block app startup or surface an error for this.
  }
}
