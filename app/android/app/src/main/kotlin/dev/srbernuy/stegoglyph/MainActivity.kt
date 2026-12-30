package dev.srbernuy.stegoglyph

import android.app.ActivityManager
import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.srbernuy.stegoglyph/memory")
            .setMethodCallHandler { call, result ->
                if (call.method == "available") {
                    val manager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                    val info = ActivityManager.MemoryInfo()
                    manager.getMemoryInfo(info)
                    val usable = (info.availMem - info.threshold).coerceAtLeast(0L)
                    result.success(if (manager.isLowRamDevice) usable.coerceAtMost(512L * 1024 * 1024) else usable)
                } else {
                    result.notImplemented()
                }
            }
    }
}
