package com.intellicraft.qrify

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "qrify/export")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installed" -> result.success(SHARE_APPS.filter(::isInstalled))
                    "shareTo" -> result.success(
                        shareTo(
                            call.argument<String>("package")!!,
                            File(call.argument<String>("path")!!),
                            call.argument<String>("mime")!!,
                        )
                    )
                    "saveToDownloads" -> result.success(
                        try {
                            saveToDownloads(
                                File(call.argument<String>("path")!!),
                                call.argument<String>("name")!!,
                                call.argument<String>("mime")!!,
                            )
                        } catch (e: Exception) {
                            false
                        }
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private fun isInstalled(pkg: String): Boolean = try {
        packageManager.getPackageInfo(pkg, 0)
        true
    } catch (e: Exception) {
        false
    }

    /** Opens [pkg]'s share screen directly with the file attached. */
    private fun shareTo(pkg: String, file: File, mime: String): Boolean {
        if (!isInstalled(pkg)) return false
        val uri = FileProvider.getUriForFile(this, "$packageName.export", file)
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = mime
            putExtra(Intent.EXTRA_STREAM, uri)
            setPackage(pkg)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        return try {
            startActivity(intent)
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    /** Android 10+: copies [file] into Downloads/QRify. Returns false on older versions. */
    private fun saveToDownloads(file: File, name: String, mime: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/QRify")
        }
        val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: return false
        contentResolver.openOutputStream(uri)?.use { out ->
            file.inputStream().use { it.copyTo(out) }
        } ?: return false
        return true
    }

    companion object {
        private val SHARE_APPS = listOf("com.whatsapp", "com.whatsapp.w4b", "com.facebook.orca")
    }
}
