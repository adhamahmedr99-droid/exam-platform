package io.github.adhamahmedr99_droid.twa

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "exam/abi").setMethodCallHandler { call, result ->
            if (call.method == "supportedAbis") result.success(Build.SUPPORTED_ABIS.toList())
            else result.notImplemented()
        }
    }
}
