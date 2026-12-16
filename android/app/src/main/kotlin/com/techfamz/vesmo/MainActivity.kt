package com.techfamz.vesmo

import android.content.Context
import android.telephony.TelephonyManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The SIM's and the mobile network's countries, for pricing packs in the
        // customer's currency. Neither reading needs a permission.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vesmo/region").setMethodCallHandler { call, result ->
            if (call.method != "countries") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val tm = getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
            val read = { f: (TelephonyManager) -> String? ->
                try {
                    tm?.let(f)?.lowercase() ?: ""
                } catch (e: SecurityException) {
                    ""
                }
            }
            result.success(mapOf("sim" to read { it.simCountryIso }, "network" to read { it.networkCountryIso }))
        }
    }
}
