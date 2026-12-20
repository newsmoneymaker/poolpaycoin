import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_locale.dart';
import '../l10n/lang_switcher.dart';
import '../wallet/key_manager.dart';
import '../wallet/minpayout_api.dart';
import '../wallet/network_api.dart';
import '../wallet/pool_balance_api.dart';
import '../wallet/wallet_api.dart';
import 'native_miner.dart';
import 'speedometer_gauge.dart';

/// Mobile mining -- PoolPayCoin's OWN pool only, straight to this wallet's own address. An
/// engagement feature, not a real income source (the user's own framing): real payouts, but
/// small ones, which is why the pool's minPayment was dropped 100x (1 PPC -> 0.01 PPC) alongside
/// this feature shipping.
class MiningScreen extends StatefulWidget {
  final PpcWallet wallet;
  const MiningScreen({super.key, required this.wallet});

  @override
  State<MiningScreen> createState() => _MiningScreenState();
}

class _MiningScreenState extends State<MiningScreen> with WidgetsBindingObserver {
  final _miner = NativeMiner.instance;
  NetworkInfo? _network;
  String? _error;
  late double _hashrate = _miner.lastHashrate;
  late double _peakHashrate = _miner.lastHashrate > 300 ? _miner.lastHashrate : 300;
  late bool _gotRealSample = _miner.lastHashrate > 0;
  StreamSubscription<double>? _hashrateSub;
  StreamSubscription<bool>? _donateSub;
  bool _donating = false;
  Timer? _fakeRampTimer;
  String? _startError;
  PoolBalance? _poolBalance;
  Timer? _poolBalancePoll;
  final List<String> _logLines = [];
  StreamSubscription<String>? _logSub;
  // Without this, Android freezes/kills the mining subprocess as soon as the screen turns off or
  // the app goes to background (there's a foreground-service+wake-lock keeping it alive, but
  // manufacturers' own aggressive battery managers on top of stock Android can still ignore
  // that unless the app is also explicitly exempted from battery optimization). Re-checked
  // whenever the app resumes, since granting it happens in a system settings screen outside the
  // app.
  bool _ignoringBatteryOptimizations = true;

  // A typical phone on this algorithm lands somewhere around 500-900 H/s (this session's own
  // observed runs: ~186 H/s on a weak device, ~854 H/s on a better one, both real) -- scaling the
  // gauge to the SESSION'S OWN peak with only 25% headroom (the old formula) meant the needle
  // sat right at the amber/red boundary the instant hashing stabilized, on EVERY phone regardless
  // of how fast it actually was. Doubling the headroom and adding a floor keeps a normal steady
  // reading solidly in green/amber and leaves red for a genuine, sustained spike above that.
  static const _gaugeFloor = 1200.0;
  double get _gaugeMax => (_peakHashrate * 2.0) > _gaugeFloor ? _peakHashrate * 2.0 : _gaugeFloor;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadNetwork();
    _loadPoolBalance();
    _checkBatteryOptimization();
    _poolBalancePoll = Timer.periodic(const Duration(seconds: 60), (_) => _loadPoolBalance());
    _hashrateSub = _miner.hashrateStream.listen((hs) => setState(() {
      _hashrate = hs;
      _gotRealSample = true;
      _fakeRampTimer?.cancel();
      _fakeRampTimer = null;
      if (hs > _peakHashrate) _peakHashrate = hs;
    }));
    _donating = _miner.donating;
    _donateSub = _miner.donateStream.listen((d) => setState(() => _donating = d));
    _logSub = _miner.logStream.listen((line) => setState(() {
      _logLines.add(line);
      if (_logLines.length > 200) _logLines.removeAt(0);
    }));
    if (_miner.isRunning && !_gotRealSample) _startFakeRamp();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkBatteryOptimization();
  }

  Future<void> _checkBatteryOptimization() async {
    final ok = await _miner.isIgnoringBatteryOptimizations();
    if (!mounted) return;
    setState(() { _ignoringBatteryOptimizations = ok; });
  }

  Future<void> _loadPoolBalance() async {
    try {
      final balance = await PoolBalanceApi.fetch(widget.wallet.addressString);
      if (!mounted) return;
      setState(() { _poolBalance = balance; });
    } catch (_) {
      // transient network error -- next 60s poll retries
    }
  }

  @override
  void dispose() {
    // Deliberately does NOT stop/dispose the miner itself -- it's a single app-wide instance
    // meant to keep mining across screens, until the user taps Stop. Only this screen's own
    // stream subscription needs cleaning up.
    WidgetsBinding.instance.removeObserver(this);
    _hashrateSub?.cancel();
    _donateSub?.cancel();
    _logSub?.cancel();
    _fakeRampTimer?.cancel();
    _poolBalancePoll?.cancel();
    super.dispose();
  }

  // Xmrig only prints a hashrate line every ~10s (log-tailing polls every 2s on top of that), so
  // the first REAL reading can take 10-20s to show up -- long enough that someone watching a
  // needle frozen at zero assumes nothing is happening. This eases the needle from zero toward a
  // conservative placeholder in the meantime; the moment a real sample arrives (see the stream
  // listener above) this timer is cancelled and the needle snaps to the measured value instead.
  void _startFakeRamp() {
    _fakeRampTimer?.cancel();
    const target = 120.0;
    _fakeRampTimer = Timer.periodic(const Duration(milliseconds: 400), (timer) {
      if (_gotRealSample || !_miner.isRunning || !mounted) { timer.cancel(); return; }
      setState(() { _hashrate += (target - _hashrate) * 0.12; });
    });
  }

  Future<void> _loadNetwork() async {
    try {
      final info = await NetworkApi.fetch();
      if (!mounted) return;
      setState(() { _network = info; _error = null; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); });
    }
  }

  Future<void> _toggle() async {
    if (_miner.isRunning) {
      await _miner.stop();
      _fakeRampTimer?.cancel();
      _fakeRampTimer = null;
      setState(() { _hashrate = 0; });
      return;
    }
    final level = await _showMinPayoutDialog();
    if (level == null) return; // user cancelled
    setState(() { _startError = null; _logLines.clear(); });
    try {
      await _miner.start(widget.wallet.addressString);
      setState(() { _hashrate = 0; _gotRealSample = false; });
      _startFakeRamp();
      unawaited(_applyMinPayout(level));
      if (!_ignoringBatteryOptimizations) {
        unawaited(_miner.requestIgnoreBatteryOptimizations().then((_) => _checkBatteryOptimization()));
      }
    } catch (e) {
      setState(() { _startError = e.toString(); });
    }
  }

  // The pool only accepts a payout-threshold change for an address+IP pair it has already seen
  // mining (anti-abuse check in api.js), which can't be true yet the very first time someone
  // starts mining on a given phone -- the login that records the IP happens a moment after
  // _miner.start() returns. So this applies in the background with a couple of retries instead
  // of blocking the start dialog on it.
  Future<void> _applyMinPayout(double level) async {
    for (final delay in [const Duration(seconds: 8), const Duration(seconds: 15)]) {
      await Future.delayed(delay);
      if (!mounted) return;
      try {
        final err = await MinPayoutApi.set(widget.wallet.addressString, level);
        if (err == null) return; // saved
      } catch (_) {
        // transient network error -- next retry (if any) tries again
      }
    }
  }

  // Shown every time mining is (re-)started -- small real payouts on a brand-new chain are fun
  // at first but get old fast, so make the threshold easy to raise right from the start screen
  // rather than something the user has to go hunting for in a settings menu.
  Future<double?> _showMinPayoutDialog() async {
    double? current;
    String? loadError;
    try {
      current = await MinPayoutApi.fetch(widget.wallet.addressString);
    } catch (e) {
      loadError = e.toString();
    }
    if (!mounted) return null;
    final controller = TextEditingController(text: current?.toStringAsFixed(2) ?? '0.01');
    String? validationError;
    return showDialog<double>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(t('minPayoutTitle')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('minPayoutBody')),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: '${t('minPayoutLabel')} (PPC)'),
              ),
              if (loadError != null) ...[
                const SizedBox(height: 8),
                Text(t('minPayoutLoadError'), style: const TextStyle(color: Colors.orange, fontSize: 12)),
              ],
              if (validationError != null) ...[
                const SizedBox(height: 8),
                Text(validationError!, style: const TextStyle(color: Colors.red, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(t('cancel'))),
            FilledButton(
              onPressed: () {
                final level = double.tryParse(controller.text.replaceAll(',', '.'));
                if (level == null || level <= 0) {
                  setDialogState(() { validationError = t('minPayoutBadValue'); });
                  return;
                }
                Navigator.of(ctx).pop(level);
              },
              child: Text(t('startMining')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final forecast = (_network != null && _hashrate > 0) ? _network!.estimatedPpcPerDay(_hashrate) : null;
    return Scaffold(
      appBar: AppBar(title: Text(t('minePpc')), actions: const [LangSwitcher()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_network != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('networkPanelTitle'), style: const TextStyle(color: Colors.grey)),
                    const SizedBox(height: 6),
                    Text('${t('blockHeight')}: ${_network!.height}'),
                    Text('${t('networkHashrate')}: ${formatHashrate(_network!.networkHashps)}'),
                    Text('${t('difficulty')}: ${formatDifficulty(_network!.difficulty)}'),
                    Text('${t('blockReward')}: ${_network!.blockReward} PPC (~${_network!.blockTimeTargetSeconds}s/block)'),
                  ],
                ),
              ),
            )
          else if (_error != null)
            Text(_error!, style: const TextStyle(color: Colors.red))
          else
            const Center(child: CircularProgressIndicator()),
          const SizedBox(height: 16),
          Card(
            color: _miner.isRunning ? Theme.of(context).colorScheme.primaryContainer : null,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Center(
                    child: SpeedometerGauge(
                      value: _hashrate,
                      maxValue: _gaugeMax,
                      label: 'H/s',
                    ),
                  ),
                  Text(
                    _miner.isRunning ? t('mining') : t('notMining'),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  if (_donating) ...[
                    const SizedBox(height: 4),
                    Text(
                      t('donateNotice'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: Colors.grey, fontStyle: FontStyle.italic),
                    ),
                  ],
                  if (_miner.isRunning && !_ignoringBatteryOptimizations) ...[
                    const SizedBox(height: 8),
                    Text(
                      t('batteryOptimizationNotice'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: Colors.orange),
                    ),
                    TextButton(
                      onPressed: () async {
                        await _miner.requestIgnoreBatteryOptimizations();
                        await _checkBatteryOptimization();
                      },
                      child: Text(t('batteryOptimizationButton')),
                    ),
                  ],
                  if (forecast != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${t('estimatedEarnings')}: ~${forecast.toStringAsFixed(6)} ${t('perDay')}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      t('luckNote'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _toggle,
                    icon: Icon(_miner.isRunning ? Icons.stop : Icons.play_arrow),
                    label: Text(_miner.isRunning ? t('stopMining') : t('startMining')),
                  ),
                  if (_startError != null) ...[
                    const SizedBox(height: 12),
                    Text(_startError!, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => launchUrl(
                      Uri.parse('https://ppc.pool-pay.com/?PPC=${widget.wallet.addressString}#worker_stats'),
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Icons.open_in_new),
                    label: Text(t('openOnPool')),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t('poolBalanceTitle'), style: const TextStyle(color: Colors.grey)),
                  const SizedBox(height: 6),
                  if (_poolBalance != null && _poolBalance!.pendingEstimate > BigInt.zero)
                    Text(
                      '${t('poolBalanceEstimate')}: ~${formatCoinAmount(_poolBalance!.pendingEstimate)} PPC',
                      style: TextStyle(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
                    ),
                  Text('${t('poolBalancePending')}: ${_poolBalance != null ? formatCoinAmount(_poolBalance!.balance) : '--'} PPC'),
                  Text('${t('poolBalancePaid')}: ${_poolBalance != null ? formatCoinAmount(_poolBalance!.paid) : '--'} PPC'),
                  const SizedBox(height: 8),
                  Text(
                    t('poolBalanceMaturityNote'),
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_logLines.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('logTitle'), style: const TextStyle(color: Colors.grey)),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 160,
                      child: ListView.builder(
                        reverse: true,
                        itemCount: _logLines.length,
                        itemBuilder: (context, i) => Text(
                          _logLines[_logLines.length - 1 - i],
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 10),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text(
            t('miningFooterNote'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
