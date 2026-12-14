package app.lamma.lamma

import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailabilityLight
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lamma/google_play_services")
            .setMethodCallHandler { call, result ->
                if (call.method == "isAvailable") {
                    val status = GoogleApiAvailabilityLight.getInstance().isGooglePlayServicesAvailable(this)
                    result.success(status == ConnectionResult.SUCCESS)
                } else {
                    result.notImplemented()
                }
            }
    }
}
