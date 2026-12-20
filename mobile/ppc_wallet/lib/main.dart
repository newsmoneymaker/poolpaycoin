import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:coinlib/coinlib.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'about_screen.dart';
import 'account/my_account_screen.dart';
import 'buy/buy_ppc_screen.dart';
import 'config/build_flavor.dart';
import 'news_screen.dart';
import 'l10n/app_locale.dart';
import 'l10n/lang_switcher.dart';
import 'shop/generate_screen.dart';
import 'wallet/history_api.dart';
import 'wallet/history_screen.dart';
import 'wallet/key_manager.dart';
import 'wallet/network_api.dart';
import 'wallet/notification_service.dart';
import 'wallet/ppc_network.dart';
import 'wallet/send_tx.dart';
import 'wallet/qr_scan_screen.dart';
import 'wallet/usage_stats.dart';
import 'wallet/wallet_api.dart';
import 'mining/mining_screen.dart';
import 'sell_ppc_screen.dart';

// Lets a tapped order-confirmation notification (see OrderWatcher) jump straight to a screen
// from outside the widget tree -- there's no BuildContext of our own at the point a
// notification tap arrives.
final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadCoinlib();
  await AppLocale.instance.load();
  await NotificationService.init();
  NotificationService.onTap = _handleNotificationTap;
  unawaited(pingUsageStats());
  runApp(const PpcWalletApp());
}

// Payloads set by OrderWatcher: "generate:<code>" once AI-generation credits land (straight to
// the Generate screen, pre-filled), or "myaccount" for an NFT/subscription purchase (there's no
// single-item screen for those -- "My account" is where both already live).
Future<void> _handleNotificationTap(String payload) async {
  final nav = navigatorKey.currentState;
  if (nav == null) return;
  if (payload.startsWith('generate:')) {
    final code = payload.substring('generate:'.length);
    nav.push(MaterialPageRoute(builder: (_) => GenerateScreen(initialCode: code.isEmpty ? null : code)));
  } else if (payload == 'myaccount') {
    final wallet = await KeyManager.loadExisting();
    if (wallet != null) nav.push(MaterialPageRoute(builder: (_) => MyAccountScreen(wallet: wallet)));
  }
}

class PpcWalletApp extends StatelessWidget {
  const PpcWalletApp({super.key});

  @override
  Widget build(BuildContext context) {
    // AnimatedBuilder here is the single rebuild point for a language switch -- every screen
    // below reads t() at build time, so just rebuilding the tree root is enough, no per-screen
    // listener wiring needed.
    return AnimatedBuilder(
      animation: AppLocale.instance,
      builder: (context, _) => MaterialApp(
        navigatorKey: navigatorKey,
        title: 'PPC Wallet',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFB8742E)),
          useMaterial3: true,
        ),
        home: const WalletHome(),
      ),
    );
  }
}

class WalletHome extends StatefulWidget {
  const WalletHome({super.key});
  @override
  State<WalletHome> createState() => _WalletHomeState();
}

class _WalletHomeState extends State<WalletHome> {
  PpcWallet? _wallet;
  BigInt? _balance;
  List<Utxo> _utxos = [];
  bool _loading = true;
  String? _error;
  final _mnemonicController = TextEditingController();
  NetworkInfo? _network;
  Timer? _pollTimer;
  final Set<String> _seenTxKeys = {};
  bool _historySeeded = false;
  static const _balanceHiddenPrefKey = 'ppc_wallet_balance_hidden';
  bool _balanceHidden = false;

  @override
  void initState() {
    super.initState();
    _loadBalanceHidden();
    _bootstrap();
    _loadNetwork();
    // Periodic background check so a payout that lands while the app is just sitting open --
    // whether mined from this phone or from a desktop miner pointed at the same wallet address --
    // shows up without the user having to pull-to-refresh. Also the only way local notifications
    // for "coins received"/"send confirmed" can fire (see notification_service.dart's own caveat:
    // this is app-driven polling, not real server push, so it only works while the app is alive).
    _pollTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (_wallet == null) return;
      _refreshBalanceSilently();
      _loadNetwork();
      _pollHistoryForNotifications();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _seedHistorySilently() async {
    if (_wallet == null) return;
    try {
      final items = await HistoryApi.fetch(_wallet!.addressString, limit: 50);
      _seenTxKeys.addAll(items.map((e) => '${e.txid}:${e.direction}'));
    } catch (_) {
      // non-fatal -- if this fails we just risk one false notification on the next poll
    } finally {
      _historySeeded = true;
    }
  }

  Future<void> _pollHistoryForNotifications() async {
    if (_wallet == null || !_historySeeded) return;
    try {
      final items = await HistoryApi.fetch(_wallet!.addressString, limit: 20);
      for (final item in items) {
        final key = '${item.txid}:${item.direction}';
        if (_seenTxKeys.contains(key)) continue;
        _seenTxKeys.add(key);
        final amount = '${formatCoinAmount(coinToAtomic(item.amount))} PPC';
        if (item.direction == 'in') {
          NotificationService.show(t('notifyReceivedTitle'), '${t('notifyReceivedBody')} $amount');
        } else {
          NotificationService.show(t('notifySentTitle'), '${t('notifySentBody')} $amount');
        }
      }
    } catch (_) {
      // transient network error -- next tick retries
    }
  }

  Future<void> _refreshBalanceSilently() async {
    if (_wallet == null) return;
    try {
      final result = await WalletApi.fetchUtxos(_wallet!.addressString);
      if (!mounted) return;
      setState(() { _balance = result.balance; _utxos = result.utxos; });
    } catch (_) {
      // transient network error -- next tick retries, no need to surface a spinner/error for this
    }
  }

  Future<void> _loadBalanceHidden() async {
    final prefs = await SharedPreferences.getInstance();
    final hidden = prefs.getBool(_balanceHiddenPrefKey) ?? false;
    if (!mounted) return;
    setState(() { _balanceHidden = hidden; });
  }

  Future<void> _toggleBalanceHidden() async {
    setState(() { _balanceHidden = !_balanceHidden; });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_balanceHiddenPrefKey, _balanceHidden);
  }

  Future<void> _loadNetwork() async {
    try {
      final info = await NetworkApi.fetch();
      if (!mounted) return;
      setState(() { _network = info; });
    } catch (_) {
      // non-fatal -- the rest of the wallet still works without this panel
    }
  }

  Future<void> _bootstrap() async {
    setState(() { _loading = true; _error = null; });
    try {
      var wallet = await KeyManager.loadExisting();
      if (wallet == null) {
        setState(() { _wallet = null; _loading = false; });
        return;
      }
      _wallet = wallet;
      await _refreshBalance();
      _seedHistorySilently();
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _refreshBalance() async {
    if (_wallet == null) return;
    setState(() { _loading = true; _error = null; });
    try {
      final result = await WalletApi.fetchUtxos(_wallet!.addressString);
      setState(() {
        _balance = result.balance;
        _utxos = result.utxos;
        _loading = false;
      });
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _createWallet() async {
    final wallet = await KeyManager.createNew();
    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text(t('writeDownPhraseTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('writeDownPhraseBody'), style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            SelectableText(wallet.mnemonic, style: const TextStyle(fontFamily: 'monospace')),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(t('wroteItDown')),
          ),
        ],
      ),
    );
    setState(() { _wallet = wallet; });
    await _refreshBalance();
    _historySeeded = true; // brand new address -- nothing to seed, no false "received" notification risk
  }

  // Shown only ONCE at creation otherwise (_createWallet's dialog) -- added so a phrase that
  // wasn't written down then can still be backed up later, before e.g. a reinstall wipes
  // flutter_secure_storage and takes the wallet (and anything tied to its address) with it.
  Future<void> _showRecoveryPhrase() async {
    if (_wallet == null || !mounted) return;
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(t('yourRecoveryPhrase')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('recoveryPhraseWarning'), style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            SelectableText(_wallet!.mnemonic, style: const TextStyle(fontFamily: 'monospace')),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: _wallet!.mnemonic)),
            child: Text(t('copy')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(t('close')),
          ),
        ],
      ),
    );
  }

  Future<void> _importWallet() async {
    try {
      final wallet = await KeyManager.importMnemonic(_mnemonicController.text);
      setState(() { _wallet = wallet; });
      await _refreshBalance();
      _seedHistorySilently(); // imported wallet may already have real history -- don't notify for old tx
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_wallet == null) {
      return Scaffold(
        appBar: AppBar(title: Text(t('appTitle')), actions: const [LangSwitcher()]),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FilledButton(onPressed: _createWallet, child: Text(t('createWallet'))),
              const SizedBox(height: 24),
              Text(t('orRestore')),
              const SizedBox(height: 12),
              TextField(
                controller: _mnemonicController,
                decoration: InputDecoration(
                  labelText: t('recoveryPhraseLabel'),
                  border: const OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _importWallet, child: Text(t('restoreWallet'))),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t('appTitle')),
        actions: [
          if (kShopEnabled)
            IconButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => MyAccountScreen(wallet: _wallet!)),
              ),
              icon: const Icon(Icons.account_circle),
              tooltip: t('myAccount'),
            ),
          IconButton(onPressed: _showRecoveryPhrase, icon: const Icon(Icons.key), tooltip: t('showRecoveryPhrase')),
          IconButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => HistoryScreen(wallet: _wallet!)),
            ),
            icon: const Icon(Icons.history),
            tooltip: t('transactionHistory'),
          ),
          IconButton(onPressed: _loading ? null : _refreshBalance, icon: const Icon(Icons.refresh)),
          const LangSwitcher(),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshBalance,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewPadding.bottom),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Text(t('balance'), style: const TextStyle(color: Colors.grey)),
                    const SizedBox(height: 4),
                    _loading
                        ? const CircularProgressIndicator()
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                _balanceHidden
                                    ? '-----'
                                    : '${formatCoinAmountShort(_balance ?? BigInt.zero)} PPC',
                                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
                              ),
                              IconButton(
                                onPressed: _toggleBalanceHidden,
                                icon: Icon(_balanceHidden ? Icons.visibility_off : Icons.visibility, size: 20),
                                tooltip: t(_balanceHidden ? 'showBalance' : 'hideBalance'),
                              ),
                            ],
                          ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(_error!, style: const TextStyle(color: Colors.red)),
                    ],
                  ],
                ),
              ),
            ),
            if (_network != null) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t('networkPanelTitle'), style: const TextStyle(color: Colors.grey, fontSize: 12)),
                      const SizedBox(height: 4),
                      Text('${t('blockHeight')}: ${_network!.height}'),
                      Text('${t('networkHashrate')}: ${formatHashrate(_network!.networkHashps)}'),
                      Text('${t('difficulty')}: ${formatDifficulty(_network!.difficulty)}'),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => ReceiveScreen(wallet: _wallet!)),
                    ),
                    icon: const Icon(Icons.call_received),
                    label: Text(t('receive')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SendScreen(wallet: _wallet!, utxos: _utxos),
                        ),
                      );
                      _refreshBalance();
                    },
                    icon: const Icon(Icons.call_made),
                    label: Text(t('send')),
                  ),
                ),
              ],
            ),
            if (kShopEnabled) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => BuyPpcScreen(wallet: _wallet!)),
                  ),
                  icon: const Icon(Icons.shopping_cart),
                  label: Text(t('buyPpc')),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => SellPpcScreen(wallet: _wallet!)),
                  ),
                  icon: const Icon(Icons.storefront),
                  label: Text(t('sellPpc')),
                ),
              ),
            ],
            if (kMiningEnabled) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => MiningScreen(wallet: _wallet!)),
                  ),
                  icon: const Icon(Icons.bolt),
                  label: Text(t('minePpc')),
                ),
              ),
            ],
            if (!kShopEnabled && !kMiningEnabled) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse('https://github.com/newsmoneymaker/poolpaycoin/releases/latest'),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: Text(t('extendedVersionNote')),
              ),
            ],
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                TextButton.icon(
                  onPressed: () => launchUrl(
                    Uri.parse('https://discord.com/invite/Bqwz43R'),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.forum, size: 18),
                  label: Text(t('discord')),
                ),
                TextButton.icon(
                  onPressed: () => launchUrl(Uri.parse('mailto:admin@pool-pay.com')),
                  icon: const Icon(Icons.email, size: 18),
                  label: const Text('admin@pool-pay.com'),
                ),
                TextButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const NewsScreen()),
                  ),
                  icon: const Icon(Icons.campaign, size: 18),
                  label: Text(t('news')),
                ),
                TextButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AboutScreen()),
                  ),
                  icon: const Icon(Icons.info_outline, size: 18),
                  label: Text(t('about')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ReceiveScreen extends StatelessWidget {
  final PpcWallet wallet;
  const ReceiveScreen({super.key, required this.wallet});

  @override
  Widget build(BuildContext context) {
    final addr = wallet.addressString;
    return Scaffold(
      appBar: AppBar(title: const Text('Receive PPC')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              color: Colors.white,
              child: QrImageView(data: addr, size: 220),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SelectableText(addr, textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'monospace')),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => Clipboard.setData(ClipboardData(text: addr)),
              icon: const Icon(Icons.copy),
              label: const Text('Copy address'),
            ),
          ],
        ),
      ),
    );
  }
}

class SendScreen extends StatefulWidget {
  final PpcWallet wallet;
  final List<Utxo> utxos;
  const SendScreen({super.key, required this.wallet, required this.utxos});

  @override
  State<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends State<SendScreen> {
  final _addressController = TextEditingController();
  final _amountController = TextEditingController();
  bool _sending = false;
  String? _status;

  Future<void> _send() async {
    setState(() { _sending = true; _status = null; });
    try {
      final P2WPKHAddress toAddress;
      try {
        final parsed = Address.fromString(_addressController.text.trim(), ppcMainnet);
        if (parsed is! P2WPKHAddress) throw ArgumentError('Only native PPC (bech32) addresses are supported');
        toAddress = parsed;
      } catch (_) {
        throw ArgumentError('Invalid PPC address');
      }

      final amount = double.tryParse(_amountController.text.trim());
      if (amount == null || amount <= 0) throw ArgumentError('Invalid amount');
      final amountAtomic = coinToAtomic(amount);

      final feeRate = await WalletApi.fetchFeeRatePerKb();
      final built = await SendTxBuilder.build(
        wallet: widget.wallet,
        utxos: widget.utxos,
        toAddress: toAddress,
        amountAtomic: amountAtomic,
        feeRatePerKb: feeRate,
      );

      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Confirm send'),
          content: Text(
            'Send ${formatCoinAmount(amountAtomic)} PPC to\n${toAddress.toString()}\n\n'
            'Network fee: ${formatCoinAmount(built.fee)} PPC\n'
            'Total: ${formatCoinAmount(built.totalSpent)} PPC',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Send')),
          ],
        ),
      );
      if (confirmed != true) {
        setState(() { _sending = false; });
        return;
      }

      final txid = await WalletApi.broadcast(built.rawHex);
      setState(() { _status = 'Sent! txid: $txid'; _sending = false; });
    } catch (e) {
      setState(() { _status = e.toString(); _sending = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Send PPC')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _addressController,
              decoration: InputDecoration(
                labelText: 'Recipient PPC address',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.qr_code_scanner),
                  tooltip: t('scanQr'),
                  onPressed: () async {
                    final result = await Navigator.of(context).push<String>(
                      MaterialPageRoute(builder: (_) => const QrScanScreen()),
                    );
                    if (result != null && result.isNotEmpty) {
                      _addressController.text = result;
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountController,
              decoration: const InputDecoration(labelText: 'Amount (PPC)', border: OutlineInputBorder()),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _sending ? null : _send,
              child: _sending ? const CircularProgressIndicator() : const Text('Send'),
            ),
            if (_status != null) ...[
              const SizedBox(height: 16),
              Text(_status!),
            ],
          ],
        ),
      ),
    );
  }
}
