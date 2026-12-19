package com.poolpay.ppc_wallet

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

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "nativeLibraryDir") {
                result.success(applicationContext.applicationInfo.nativeLibraryDir)
            } else {
                result.notImplemented()
            }
        }
    }
}
