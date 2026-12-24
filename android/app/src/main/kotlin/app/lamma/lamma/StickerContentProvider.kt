package app.lamma.lamma

import android.content.ContentProvider
import android.content.ContentValues
import android.content.res.AssetFileDescriptor
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import java.io.File
import java.io.FileNotFoundException
import org.json.JSONArray
import org.json.JSONObject

/**
 * Gives WhatsApp the sticker pack that Dart keeps in `files/stickers` (sticker_pack_store.dart).
 * The paths and column names are WhatsApp's (github.com/WhatsApp/stickers): changing one breaks
 * the pack. Only WhatsApp can read it, by the permission on the provider in the manifest, and
 * only the files that `pack.json` names are served. The file is read on every call, because the
 * player can change the pack at any time.
 */
class StickerContentProvider : ContentProvider() {
    private val folder: File
        get() = File(requireNotNull(context).filesDir, "stickers")

    override fun onCreate() = true

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor {
        val path = uri.pathSegments
        val cursor = when (path.firstOrNull()) {
            "metadata" -> metadata(path.getOrNull(1))
            "stickers" -> stickers(path.getOrNull(1))
            else -> throw IllegalArgumentException("Unknown URI: $uri")
        }
        cursor.setNotificationUri(requireNotNull(context).contentResolver, uri)
        return cursor
    }

    private fun metadata(id: String?): MatrixCursor {
        val cursor = MatrixCursor(
            arrayOf(
                "sticker_pack_identifier",
                "sticker_pack_name",
                "sticker_pack_publisher",
                "sticker_pack_icon",
                "android_play_store_link",
                "ios_app_download_link",
                "sticker_pack_publisher_email",
                "sticker_pack_publisher_website",
                "sticker_pack_privacy_policy_website",
                "sticker_pack_license_agreement_website",
                "image_data_version",
                "whatsapp_will_not_cache_stickers",
                "animated_sticker_pack",
            ),
        )
        val pack = pack(id) ?: return cursor
        cursor.addRow(
            arrayOf<Any>(
                pack.getString("id"),
                pack.getString("name"),
                pack.getString("publisher"),
                pack.getString("tray"),
                "", "", "", "", "", "",
                pack.getString("version"),
                0,
                1,
            ),
        )
        return cursor
    }

    private fun stickers(id: String?): MatrixCursor {
        val cursor = MatrixCursor(
            arrayOf(
                "sticker_file_name",
                "sticker_emoji",
                "sticker_accessibility_text",
                "sticker_sound_file_name",
            ),
        )
        val pack = pack(id) ?: return cursor
        for (sticker in pack.getJSONArray("stickers").objects()) {
            val emojis = sticker.optJSONArray("emojis") ?: JSONArray()
            cursor.addRow(
                arrayOf<Any?>(
                    sticker.getString("image"),
                    (0 until emojis.length()).joinToString(",") { emojis.getString(it) },
                    sticker.optString("label"),
                    sticker.optString("sound").ifEmpty { null },
                ),
            )
        }
        return cursor
    }

    override fun openAssetFile(uri: Uri, mode: String): AssetFileDescriptor {
        val file = openFile(uri, mode)
        return AssetFileDescriptor(file, 0, file.statSize)
    }

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        val path = uri.pathSegments
        val pack = if (path.size == 3 && path[0] == "stickers_asset") pack(path[1]) else null
        val name = path.lastOrNull()
        val served = pack?.let { p ->
            p.getJSONArray("stickers").objects()
                .flatMap { listOf(it.getString("image"), it.optString("sound")) } + p.getString("tray")
        }
        if (mode != "r" || name.isNullOrEmpty() || served?.contains(name) != true) {
            throw FileNotFoundException("$uri")
        }
        return ParcelFileDescriptor.open(File(folder, name), ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun getType(uri: Uri): String {
        val path = uri.pathSegments
        val authority = uri.authority
        return when (path.firstOrNull()) {
            "metadata" ->
                "vnd.android.cursor.${if (path.size > 1) "item" else "dir"}/vnd.$authority.metadata"
            "stickers" -> "vnd.android.cursor.dir/vnd.$authority.stickers"
            "stickers_asset" -> when (path.last().substringAfterLast('.')) {
                "png" -> "image/png"
                "opus" -> "audio/ogg"
                "m4a" -> "audio/mp4"
                else -> "image/webp"
            }
            else -> throw IllegalArgumentException("Unknown URI: $uri")
        }
    }

    /** The pack, when [id] is its id or null (all packs: there is one). */
    private fun pack(id: String?): JSONObject? {
        val file = File(folder, "pack.json")
        if (!file.isFile) return null
        val pack = JSONObject(file.readText())
        return pack.takeIf { id == null || id == it.getString("id") }
    }

    private fun JSONArray.objects() = (0 until length()).map { getJSONObject(it) }

    override fun insert(uri: Uri, values: ContentValues?) = throw UnsupportedOperationException()

    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) =
        throw UnsupportedOperationException()

    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?,
    ) = throw UnsupportedOperationException()
}
