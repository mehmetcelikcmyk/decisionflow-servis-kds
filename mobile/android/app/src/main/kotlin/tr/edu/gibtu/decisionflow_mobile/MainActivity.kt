package tr.edu.gibtu.decisionflow_mobile

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var debugChannel: MethodChannel? = null

    private fun readLocalMapsKey(): String {
        return try {
            val appInfo = packageManager.getApplicationInfo(
                packageName,
                PackageManager.GET_META_DATA
            )
            appInfo.metaData
                ?.getString("com.google.android.geo.API_KEY")
                ?.trim() ?: ""
        } catch (_: Exception) {
            ""
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "tr.edu.gibtu.decisionflow/config"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasGoogleMapsKey" -> {
                    val key = readLocalMapsKey()
                    result.success(key.startsWith("AIza") && key.length > 20)
                }
                "getGoogleMapsKey" -> {
                    val key = readLocalMapsKey()
                    if (key.startsWith("AIza") && key.length > 20) {
                        result.success(key)
                    } else {
                        result.success(null)
                    }
                }
                "getInitialDebugScreen" -> {
                    val isDebug =
                        (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
                    result.success(
                        if (isDebug) intent?.getStringExtra("debug_screen") else null
                    )
                }
                else -> result.notImplemented()
            }
        }

        debugChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "tr.edu.gibtu.decisionflow/debug"
        )
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val isDebug =
            (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        if (!isDebug) return
        val target = intent.getStringExtra("debug_screen")
        if (!target.isNullOrBlank()) {
            debugChannel?.invokeMethod("openDebugScreen", target)
        }
    }
}
