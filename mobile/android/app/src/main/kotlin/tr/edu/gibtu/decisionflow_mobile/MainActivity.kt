package tr.edu.gibtu.decisionflow_mobile

import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "tr.edu.gibtu.decisionflow/config"
        ).setMethodCallHandler { call, result ->
            if (call.method == "hasGoogleMapsKey") {
                try {
                    val appInfo = packageManager.getApplicationInfo(
                        packageName,
                        PackageManager.GET_META_DATA
                    )
                    val key = appInfo.metaData
                        ?.getString("com.google.android.geo.API_KEY")
                        ?.trim() ?: ""
                    result.success(key.startsWith("AIza") && key.length > 20)
                } catch (_: Exception) {
                    result.success(false)
                }
            } else {
                result.notImplemented()
            }
        }
    }
}
