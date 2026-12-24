package app.lamma.lamma

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/**
 * The Android side of `whatsapp_stickers.dart`: asks WhatsApp whether it has the pack, offers it
 * the pack, and opens the system's file picker in the folder where WhatsApp keeps its stickers.
 */
class WhatsAppStickers(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private var waiting: MethodChannel.Result? = null

    private val authority = "${activity.packageName}.stickercontentprovider"

    /** Each WhatsApp and the provider that says whether it has a pack. */
    private val whatsApps = mapOf(
        "com.whatsapp" to "com.whatsapp.provider.sticker_whitelist_check",
        "com.whatsapp.w4b" to "com.whatsapp.w4b.provider.sticker_whitelist_check",
    )

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "state" -> {
                val installed = installed()
                val id = call.argument<String>("id").orEmpty()
                result.success(
                    mapOf(
                        "installed" to installed.isNotEmpty(),
                        "added" to (installed.isNotEmpty() && installed.all { has(it, id) }),
                    ),
                )
            }
            "add" -> add(
                call.argument<String>("id").orEmpty(),
                call.argument<String>("name").orEmpty(),
                result,
            )
            "pick" -> pick(call.argument<Boolean>("sound") == true, result)
            else -> result.notImplemented()
        }
    }

    private fun installed() = whatsApps.keys.filter {
        activity.packageManager.getLaunchIntentForPackage(it) != null
    }

    private fun has(app: String, id: String): Boolean {
        val uri = Uri.parse("content://${whatsApps[app]}/is_whitelisted").buildUpon()
            .appendQueryParameter("authority", authority)
            .appendQueryParameter("identifier", id)
            .build()
        return try {
            activity.contentResolver.query(uri, null, null, null, null)?.use {
                it.moveToFirst() && it.getInt(it.getColumnIndexOrThrow("result")) == 1
            } ?: false
        } catch (e: Exception) {
            false // a WhatsApp too old for sticker packs
        }
    }

    private fun add(id: String, name: String, result: MethodChannel.Result) {
        val intent = Intent("com.whatsapp.intent.action.ENABLE_STICKER_PACK")
            .putExtra("sticker_pack_id", id)
            .putExtra("sticker_pack_authority", authority)
            .putExtra("sticker_pack_name", name)
        // Someone with both WhatsApps is asked which one, unless one of them has the pack.
        val without = installed().filterNot { has(it, id) }
        without.singleOrNull()?.let { intent.setPackage(it) }
        start(if (without.size > 1) Intent.createChooser(intent, name) else intent, ADD, result) {
            result.success("failed")
        }
    }

    private fun pick(sound: Boolean, result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
        if (sound) {
            intent.setType("*/*")
                .putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("audio/*", "application/ogg"))
        } else {
            intent.setType("image/webp")
                .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                .putExtra(
                    DocumentsContract.EXTRA_INITIAL_URI,
                    DocumentsContract.buildDocumentUri(
                        "com.android.externalstorage.documents",
                        "primary:Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Stickers",
                    ),
                )
        }
        start(intent, PICK, result) { result.error("no_picker", null, null) }
    }

    private fun start(
        intent: Intent,
        code: Int,
        result: MethodChannel.Result,
        refused: () -> Unit,
    ) {
        if (waiting != null) return result.error("busy", null, null)
        try {
            waiting = result
            activity.startActivityForResult(intent, code)
        } catch (e: Exception) {
            waiting = null
            refused()
        }
    }

    /** True when the answer was for one of the calls above. */
    fun onActivityResult(code: Int, answer: Int, data: Intent?): Boolean {
        if (code != ADD && code != PICK) return false
        val result = waiting ?: return true
        waiting = null
        if (code == ADD) {
            val refusal = data?.getStringExtra("validation_error")
            if (refusal != null) Log.e("LammaStickers", refusal)
            result.success(
                when {
                    answer == Activity.RESULT_OK -> "added"
                    refusal != null -> "failed"
                    else -> "cancelled"
                },
            )
            return true
        }
        val clip = data?.clipData
        val picked = when {
            answer != Activity.RESULT_OK -> emptyList()
            clip != null -> (0 until clip.itemCount).mapNotNull { clip.getItemAt(it).uri }
            else -> listOfNotNull(data?.data)
        }
        thread {
            // A file too big for any sticker is cut short here, and refused by Dart's check.
            val files = picked.take(MAX_FILES).mapNotNull { uri ->
                runCatching {
                    activity.contentResolver.openInputStream(uri)?.use { it.readAtMost(MAX_BYTES) }
                }.getOrNull()
            }
            activity.runOnUiThread { result.success(files) }
        }
        return true
    }

    private fun java.io.InputStream.readAtMost(limit: Int): ByteArray {
        val out = java.io.ByteArrayOutputStream()
        val buffer = ByteArray(64 * 1024)
        while (out.size() <= limit) {
            val read = read(buffer)
            if (read < 0) break
            out.write(buffer, 0, read)
        }
        return out.toByteArray()
    }

    private companion object {
        const val ADD = 7301
        const val PICK = 7302
        const val MAX_FILES = 30
        const val MAX_BYTES = 1_000_000
    }
}
