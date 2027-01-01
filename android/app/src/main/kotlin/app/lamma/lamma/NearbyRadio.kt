package app.lamma.lamma

import android.Manifest
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.ParcelUuid
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The Android side of `nearby_radio.dart`: broadcasts one Bluetooth service UUID and listens for
 * others like it. What a UUID means is Dart's business; nothing here reads a room's code.
 *
 * Android 12 asks for "Nearby devices". Before it, broadcasting needs no question and scanning
 * needs the location permission (and the phone's location switched on), which is Android's own rule
 * for Bluetooth; the app never reads a location.
 */
class NearbyRadio(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {
    private val methods = MethodChannel(messenger, "app.lamma/nearby")
    private val found = EventChannel(messenger, "app.lamma/nearby/found")
    private val changes = EventChannel(messenger, "app.lamma/nearby/changes")

    private var asking: MethodChannel.Result? = null
    private var askedFor = SHARE

    /** Whether a second "no" was possible: Android never shuts the question on the first. */
    private var askedBefore = false

    /** The player said no for good: only the phone's settings can undo it. */
    private var refused = false

    private var advertising: AdvertiseCallback? = null
    private var scanning: ScanCallback? = null
    private var receiver: BroadcastReceiver? = null

    private val adapter: BluetoothAdapter?
        get() = (activity.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter

    init {
        methods.setMethodCallHandler(this)
        found.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink) =
                scan(arguments as? String ?: "", sink)

            override fun onCancel(arguments: Any?) = stopScan()
        })
        changes.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink) = watch(sink)

            override fun onCancel(arguments: Any?) = unwatch()
        })
    }

    /** The engine is going: nothing may stay on the air without it. */
    fun dispose() {
        stopSharing()
        stopScan()
        unwatch()
        methods.setMethodCallHandler(null)
        found.setStreamHandler(null)
        changes.setStreamHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "access" -> result.success(access(call.arguments as? String ?: SHARE))
            "request" -> request(call.arguments as? String ?: SHARE, result)
            "share" -> share(call.arguments as? String ?: "", result)
            "stopSharing" -> {
                stopSharing()
                result.success(null)
            }
            "openSettings" -> result.success(openSettings(call.arguments as? String ?: ""))
            else -> result.notImplemented()
        }
    }

    private fun permissions(use: String): List<String> = when {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.S ->
            // One question covers both, so a player is not asked again on their first room.
            listOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_ADVERTISE)
        use == FIND -> listOf(Manifest.permission.ACCESS_FINE_LOCATION)
        else -> emptyList()
    }

    private fun granted(use: String) = permissions(use).all {
        activity.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
    }

    private fun access(use: String): String {
        val adapter = adapter
        val hasRadio = activity.packageManager.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH_LE)
        if (adapter == null || !hasRadio) return "unsupported"
        if (!granted(use)) {
            return when {
                refused -> "blocked"
                Build.VERSION.SDK_INT < Build.VERSION_CODES.S -> "askLocation"
                else -> "ask"
            }
        }
        refused = false
        return try {
            when {
                !adapter.isEnabled -> "off"
                // Some older phones can listen and not broadcast.
                use == SHARE && adapter.bluetoothLeAdvertiser == null -> "unsupported"
                use == FIND && !locationReady() -> "locationOff"
                else -> "ready"
            }
        } catch (e: SecurityException) {
            "ask"
        }
    }

    /** Before Android 12 a scan finds nothing, and says nothing, while location is off. */
    private fun locationReady(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) return true
        val location = activity.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
            ?: return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) return location.isLocationEnabled
        return listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)
            .any { runCatching { location.isProviderEnabled(it) }.getOrDefault(false) }
    }

    private fun request(use: String, result: MethodChannel.Result) {
        if (granted(use) || asking != null) return result.success(access(use))
        asking = result
        askedFor = use
        val kept = activity.getSharedPreferences("lamma_nearby", Context.MODE_PRIVATE)
        askedBefore = kept.getBoolean("asked_$use", false)
        kept.edit().putBoolean("asked_$use", true).apply()
        activity.requestPermissions(permissions(use).toTypedArray(), REQUEST)
    }

    /** True when the answer was for [request]. */
    fun onRequestPermissionsResult(code: Int): Boolean {
        if (code != REQUEST) return false
        val result = asking ?: return true
        asking = null
        // A "no" Android will not ask about again comes with no reason to explain. So does a
        // question the player only brushed away, which is why the first one never counts.
        refused = askedBefore && !granted(askedFor) &&
            permissions(askedFor).none { activity.shouldShowRequestPermissionRationale(it) }
        result.success(access(askedFor))
        return true
    }

    private fun share(uuid: String, result: MethodChannel.Result) {
        stopSharing()
        try {
            val advertiser = adapter?.bluetoothLeAdvertiser ?: return result.success(false)
            val settings = AdvertiseSettings.Builder()
                .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_BALANCED)
                .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_MEDIUM)
                .setConnectable(false)
                .setTimeout(0)
                .build()
            // The UUID and nothing else: no phone name, no number that follows the phone around.
            val data = AdvertiseData.Builder()
                .setIncludeDeviceName(false)
                .setIncludeTxPowerLevel(false)
                .addServiceUuid(ParcelUuid.fromString(uuid))
                .build()
            val callback = object : AdvertiseCallback() {
                private var answered = false

                override fun onStartSuccess(settingsInEffect: AdvertiseSettings?) = answer(true)

                override fun onStartFailure(errorCode: Int) {
                    Log.w(TAG, "broadcast refused: $errorCode")
                    if (advertising === this) advertising = null
                    answer(false)
                }

                private fun answer(ok: Boolean) {
                    if (answered) return
                    answered = true
                    result.success(ok)
                }
            }
            advertising = callback
            advertiser.startAdvertising(settings, data, callback)
        } catch (e: RuntimeException) {
            // The permission was taken back, the adapter went off mid-call, or the UUID is no UUID.
            Log.w(TAG, "broadcast failed", e)
            advertising = null
            result.success(false)
        }
    }

    private fun stopSharing() {
        val callback = advertising ?: return
        advertising = null
        runCatching { adapter?.bluetoothLeAdvertiser?.stopAdvertising(callback) }
    }

    /** Listens for UUIDs that start with [prefix]; the chip itself drops everything else. */
    private fun scan(prefix: String, sink: EventChannel.EventSink) {
        stopScan()
        try {
            val scanner = adapter?.bluetoothLeScanner ?: return sink.error("off", null, null)
            val filter = ScanFilter.Builder()
                .setServiceUuid(
                    ParcelUuid.fromString(prefix.padEnd(UUID_LENGTH, '0')),
                    ParcelUuid.fromString(
                        "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF".take(prefix.length)
                            .padEnd(UUID_LENGTH, '0'),
                    ),
                )
                .build()
            val settings = ScanSettings.Builder()
                .setScanMode(ScanSettings.SCAN_MODE_BALANCED)
                .build()
            val told = HashMap<String, Long>()
            val callback = object : ScanCallback() {
                override fun onScanResult(callbackType: Int, result: ScanResult) {
                    if (scanning !== this) return
                    val now = SystemClock.elapsedRealtime()
                    for (service in result.scanRecord?.serviceUuids.orEmpty()) {
                        val uuid = service.uuid.toString()
                        if (!uuid.startsWith(prefix, ignoreCase = true)) continue
                        if (now - (told[uuid] ?: -REPEAT_MS) < REPEAT_MS) continue
                        if (told.size >= MAX_TOLD) told.clear()
                        told[uuid] = now
                        sink.success(uuid)
                    }
                }

                override fun onScanFailed(errorCode: Int) {
                    if (scanning !== this) return
                    scanning = null
                    sink.error("scan", "$errorCode", null)
                }
            }
            scanning = callback
            scanner.startScan(listOf(filter), settings, callback)
        } catch (e: RuntimeException) {
            Log.w(TAG, "scan failed", e)
            scanning = null
            sink.error("scan", e.message, null)
        }
    }

    private fun stopScan() {
        val callback = scanning ?: return
        scanning = null
        runCatching { adapter?.bluetoothLeScanner?.stopScan(callback) }
    }

    /** Tells Dart that Bluetooth (or, before Android 12, location) was switched on or off. */
    private fun watch(sink: EventChannel.EventSink) {
        unwatch()
        val filter = IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            filter.addAction(LocationManager.PROVIDERS_CHANGED_ACTION)
        }
        receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = sink.success(null)
        }.also { activity.registerReceiver(it, filter) }
    }

    private fun unwatch() {
        receiver?.let { runCatching { activity.unregisterReceiver(it) } }
        receiver = null
    }

    private fun openSettings(problem: String): Boolean {
        val intent = when (problem) {
            "off" -> Intent(Settings.ACTION_BLUETOOTH_SETTINGS)
            "locationOff" -> Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)
            else -> Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", activity.packageName, null),
            )
        }
        return runCatching { activity.startActivity(intent) }.isSuccess
    }

    private companion object {
        const val TAG = "LammaNearby"
        const val SHARE = "share"
        const val FIND = "find"
        const val REQUEST = 7303
        const val UUID_LENGTH = 36
        const val REPEAT_MS = 2_000L
        const val MAX_TOLD = 64
    }
}
