package com.poolpay.ppc_wallet

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Exposes the app's own extracted native-library directory to Dart, so the mobile-mining feature
// can locate and exec() the bundled miner binary (shipped as jniLibs/<abi>/libminer.so -- a real
// ELF executable, not an actual shared library; Android extracts it with execute permission at
// install time under this directory, same trick several other Flutter-based tools use to bundle
// an arbitrary CLI binary without a true JNI integration).
class MainActivity: FlutterActivity() {
    private val CHANNEL = "pool-pay.com/native_paths"
    private val MINING_SERVICE_CHANNEL = "pool-pay.com/mining_service"

    // MiningForegroundService exists only in the "full" build flavor (not "play" -- Google Play
    // bans on-device mining). Referenced here by string, never by class literal, so this same
    // MainActivity.kt compiles for both flavors even though the class itself doesn't exist in
    // "play" -- resolved by the ClassLoader at runtime, inside a try/catch, instead.
    private val MINING_SERVICE_CLASS = "com.poolpay.ppc_wallet.MiningForegroundService"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "nativeLibraryDir") {
                result.success(applicationContext.applicationInfo.nativeLibraryDir)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MINING_SERVICE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    result.success(startMiningService())
                }
                "stop" -> {
                    try {
                        stopService(Intent().setClassName(packageName, MINING_SERVICE_CLASS))
                    } catch (_: Exception) {
                    }
                    result.success(null)
                }
                "requestIgnoreBatteryOptimizations" -> {
                    result.success(requestIgnoreBatteryOptimizations())
                }
                "isIgnoringBatteryOptimizations" -> {
                    val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                    result.success(pm.isIgnoringBatteryOptimizations(packageName))
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun startMiningService(): Boolean {
        return try {
            val intent = Intent().setClassName(packageName, MINING_SERVICE_CLASS)
            ContextCompat.startForegroundService(this, intent)
            true
        } catch (_: Exception) {
            // "play" flavor: the class genuinely doesn't exist in this APK -- no mining here.
            false
        }
    }

    private fun requestIgnoreBatteryOptimizations(): Boolean {
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (pm.isIgnoringBatteryOptimizations(packageName)) return true
        return try {
            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                data = Uri.parse("package:$packageName")
            }
            startActivity(intent)
            false
        } catch (_: Exception) {
            false
        }
    }
}
