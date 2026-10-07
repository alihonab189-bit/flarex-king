package com.reelzo.reelzo

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "flarex/native",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "startDirect" -> {
                    // Foreground service = the chain survives OEM killers.
                    // startForegroundService exists since API 26 (minSdk 24
                    // → guard for the oldest devices).
                    val i = Intent(this, DirectService::class.java)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(i)
                    } else {
                        startService(i)
                    }
                    result.success(true)
                }
                "stopDirect" -> {
                    stopService(Intent(this, DirectService::class.java))
                    result.success(true)
                }
                "isIgnoringBattery" -> {
                    val pm = getSystemService(POWER_SERVICE) as PowerManager
                    result.success(
                        pm.isIgnoringBatteryOptimizations(packageName))
                }
                "freeBytes" -> {
                    // Real free bytes on the app storage volume — the vault
                    // provisioning refuses to claim space the device does
                    // not have (honest storage, never fake a 3GB claim).
                    val st = android.os.StatFs(filesDir.absolutePath)
                    result.success(st.availableBytes)
                }
                "batteryIgnore" -> {
                    // One-tap system dialog: "Allow app to always run in
                    // background?" — requested once at login.
                    val pm = getSystemService(POWER_SERVICE) as PowerManager
                    if (!pm.isIgnoringBatteryOptimizations(packageName)) {
                        val i = Intent(
                            Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                            .setData(Uri.parse("package:$packageName"))
                        startActivity(i)
                        result.success(true)
                    } else {
                        result.success(false) // already exempt
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
