package app.lamma.lamma

import android.content.Intent
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailabilityLight
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val stickers by lazy { WhatsAppStickers(this) }
    private var nearby: NearbyRadio? = null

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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.lamma/whatsapp_stickers")
            .setMethodCallHandler(stickers)
        nearby = NearbyRadio(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        nearby?.dispose()
        nearby = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<String>, answers: IntArray) {
        if (nearby?.onRequestPermissionsResult(code) == true) return
        super.onRequestPermissionsResult(code, permissions, answers)
    }

    @Deprecated("The plugins FlutterActivity serves still answer here.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (stickers.onActivityResult(requestCode, resultCode, data)) return
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }
}
