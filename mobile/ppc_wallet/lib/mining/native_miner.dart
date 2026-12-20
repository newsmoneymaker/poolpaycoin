import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Runs the bundled poolpayminer binary (shipped as android/jniLibs/<abi>/libminer.so -- a real
/// ELF executable using the standard "name a CLI tool like a .so so Android extracts it with
/// execute permission" trick, not an actual shared library) as a subprocess, mining ONLY
/// PoolPayCoin's own pool -- this app has no business pointing it at anyone else's pool.
class NativeMiner {
  // A single app-wide instance, deliberately never disposed when a screen closes -- mining is
  // meant to keep running in the background while the app is open, across navigation, and only
  // stop when the user taps Stop (or the app process itself is killed).
  static final NativeMiner instance = NativeMiner._();
  NativeMiner._();

  static const _channel = MethodChannel('pool-pay.com/native_paths');
  // Native MiningForegroundService: holds a persistent notification + a partial wake lock while
  // mining is on, so Android doesn't freeze/kill the app process (and the subprocess running
  // inside it) when the screen turns off or the app is backgrounded. Only exists in the "full"
  // build flavor -- on "play", the native side catches the missing class and just returns false.
  static const _serviceChannel = MethodChannel('pool-pay.com/mining_service');
  static const _poolHost = 'ppc.pool-pay.com';
  // Plain TCP (5400), NOT one of the TLS ports (5401-5403): the Android NDK cross-compile of
  // poolpayminer is built with WITH_TLS=OFF (confirmed in build-android-arm64/CMakeCache.txt),
  // so this binary has no TLS support at all. Passing --tls here would silently do nothing on
  // the client side (XMRIG_FEATURE_TLS isn't compiled in, so Client::isTLS() can't ever be true)
  // while still pointing at a TLS-only port -- the pool would see a plaintext ClientHello and
  // reject it with "wrong version number", over and over, which is exactly what was happening:
  // mining never actually started, hashrate stuck at 0.
  static const _poolPort = 5400;

  Process? _process;
  final _hashrateController = StreamController<double>.broadcast();
  final _logController = StreamController<String>.broadcast();
  final _donateController = StreamController<bool>.broadcast();

  Stream<double> get hashrateStream => _hashrateController.stream;
  Stream<String> get logStream => _logController.stream;
  Stream<bool> get donateStream => _donateController.stream;
  bool get isRunning => _process != null;

  // poolpayminer's dev-fee window (see FeeTable.h/DonateStrategy.cpp): ~1 minute in every 100,
  // mining switches to a different algorithm/pool for the operator's own fee routes. Rebuilding
  // the RandomX dataset for that switch (and back) genuinely pauses hashing for a few seconds, so
  // hashrate updates are held back during this window instead of forwarded -- the gauge keeps
  // showing the last real reading rather than dipping to near-zero and looking like the miner died.
  bool donating = false;

  // So a screen that (re-)opens while mining is already running can show the current speed
  // immediately, instead of a misleading 0 until the next periodic print line arrives.
  double lastHashrate = 0;

  // XMRig-family miners print periodic lines like:
  //   speed 10s/60s/15m 123.4 125.0 120.1 H/s max 130.2 H/s
  // The 10s figure is the most responsive -- good enough for a live "current hashrate" readout.
  static final _speedLineRe = RegExp(r'speed\s+10s/60s/15m\s+([\d.]+)');

  Timer? _tailTimer;
  int _logFileOffset = 0;

  Future<void> start(String walletAddress) async {
    if (_process != null) return;
    final libDir = await _channel.invokeMethod<String>('nativeLibraryDir');
    if (libDir == null) throw Exception('could not locate native library directory');
    final binPath = '$libDir/libminer.so';
    if (!await File(binPath).exists()) {
      throw Exception('miner binary not found -- this build does not include it yet');
    }

    // On Android, Process.start's stdout pipe never actually carries this binary's log lines --
    // xmrig's ConsoleLog backend only writes when libuv's uv_guess_handle() recognizes the fd as
    // a real TTY or named pipe (confirmed empirically: piping a Linux build of this same source
    // to a plain file produced zero bytes even though mining was genuinely running), and whatever
    // Android gives Process.start evidently doesn't qualify either -- this is why hashrate stayed
    // stuck at 0 even once the pool-side connection was fixed. FileLog has no such check, it's a
    // plain libuv file write, so tell the miner to log there instead and tail that file ourselves.
    final logFile = File('${(await getTemporaryDirectory()).path}/poolpayminer.log');
    if (await logFile.exists()) await logFile.delete();
    _logFileOffset = 0;

    final args = [
      '--url', '$_poolHost:$_poolPort',
      '--user', walletAddress,
      '--pass', 'x',
      '--algo', 'rx/pp',
      '--threads', '1', // phones throttle hard under sustained multi-core load; start conservative
      '--print-time', '10',
      '--log-file', logFile.path,
    ];

    _process = await Process.start(binPath, args, runInShell: false);
    _process!.stdout.transform(const SystemEncoding().decoder).listen(_onLine);
    _process!.stderr.transform(const SystemEncoding().decoder).listen(_onLine);
    _tailTimer = Timer.periodic(const Duration(seconds: 2), (_) => _tailLogFile(logFile));
    unawaited(_process!.exitCode.then((_) {
      _process = null;
      _tailTimer?.cancel();
      _tailTimer = null;
    }));
    try {
      await _serviceChannel.invokeMethod<bool>('start');
    } catch (_) {
      // Non-fatal: mining still runs, just without the background-survival guarantee.
    }
  }

  /// Best-effort; returns true once Android reports the app is exempt from battery
  /// optimizations. If it returns false, the system settings screen was opened for the user to
  /// grant it manually -- call [isIgnoringBatteryOptimizations] again afterwards to check.
  Future<bool> requestIgnoreBatteryOptimizations() async {
    try {
      return await _serviceChannel.invokeMethod<bool>('requestIgnoreBatteryOptimizations') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isIgnoringBatteryOptimizations() async {
    try {
      return await _serviceChannel.invokeMethod<bool>('isIgnoringBatteryOptimizations') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _tailLogFile(File logFile) async {
    try {
      if (!await logFile.exists()) return;
      final length = await logFile.length();
      if (length <= _logFileOffset) return;
      final raf = await logFile.open();
      await raf.setPosition(_logFileOffset);
      final bytes = await raf.read(length - _logFileOffset);
      await raf.close();
      _logFileOffset = length;
      _onLine(const SystemEncoding().decode(bytes));
    } catch (_) {
      // transient I/O error -- next tick retries
    }
  }

  void _onLine(String chunk) {
    for (final line in chunk.split('\n')) {
      if (line.trim().isEmpty) continue;
      _logController.add(line);
      if (line.contains('dev donate started')) {
        donating = true;
        _donateController.add(true);
        continue;
      }
      if (line.contains('dev donate finished')) {
        donating = false;
        _donateController.add(false);
        continue;
      }
      final m = _speedLineRe.firstMatch(line);
      if (m != null && !donating) {
        final hs = double.tryParse(m.group(1)!);
        if (hs != null) {
          lastHashrate = hs;
          _hashrateController.add(hs);
        }
      }
    }
  }

  Future<void> stop() async {
    _process?.kill();
    _process = null;
    _tailTimer?.cancel();
    _tailTimer = null;
    lastHashrate = 0;
    donating = false;
    try {
      await _serviceChannel.invokeMethod<void>('stop');
    } catch (_) {
      // "play" flavor, or the service was never running -- nothing to stop.
    }
  }
}
