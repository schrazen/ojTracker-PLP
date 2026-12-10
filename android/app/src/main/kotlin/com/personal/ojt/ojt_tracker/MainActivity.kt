package com.personal.ojt.ojt_tracker

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.charset.StandardCharsets

class MainActivity : FlutterActivity() {
    companion object {
        private const val BACKUP_CHANNEL = "com.personal.ojt.ojt_tracker/backup"
        private const val PLATFORM_CHANNEL = "com.personal.ojt.ojt_tracker/platform"
        private const val REQUEST_PICK_BACKUP = 4107
        private const val MAX_BACKUP_BYTES = 5 * 1024 * 1024
    }

    private var pendingBackupResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, BACKUP_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickBackupJson" -> launchBackupPicker(result)
                    else -> result.notImplemented()
                }
            }
        MethodChannel(messenger, PLATFORM_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppVersion" -> result.success(readAppVersionName())
                    "openExternalUrl" -> {
                        val url = call.argument<String>("url")
                        openExternalUrl(url, result)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun readAppVersionName(): String {
        return try {
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(
                    packageName,
                    PackageManager.PackageInfoFlags.of(0),
                )
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(packageName, 0)
            }
            info.versionName ?: "1.2.1"
        } catch (_: Exception) {
            "1.2.1"
        }
    }

    private fun openExternalUrl(url: String?, result: MethodChannel.Result) {
        val trimmed = url?.trim()
        if (trimmed.isNullOrEmpty() ||
            (!trimmed.startsWith("https://") && !trimmed.startsWith("http://"))
        ) {
            result.error("INVALID_URL", "A valid http or https URL is required.", null)
            return
        }
        try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(trimmed)).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.error("OPEN_URL_FAILED", e.message, null)
        }
    }

    @Suppress("DEPRECATION")
    private fun launchBackupPicker(result: MethodChannel.Result) {
        if (pendingBackupResult != null) {
            result.error("ALREADY_ACTIVE", "A file picker is already open.", null)
            return
        }
        pendingBackupResult = result
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
                putExtra(
                    Intent.EXTRA_MIME_TYPES,
                    arrayOf("application/json", "text/plain", "application/octet-stream"),
                )
            }
            startActivityForResult(intent, REQUEST_PICK_BACKUP)
        } catch (e: Exception) {
            pendingBackupResult = null
            result.error("PICKER_FAILED", e.message, null)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQUEST_PICK_BACKUP) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }

        val callback = pendingBackupResult
        pendingBackupResult = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            callback?.success(null)
            return
        }

        try {
            val stream = contentResolver.openInputStream(uri)
            if (stream == null) {
                callback?.error("READ_FAILED", "Unable to open selected file.", null)
                return
            }
            val bytes = stream.use { input ->
                val buffer = ByteArray(8192)
                val out = ByteArrayOutputStream()
                var total = 0
                while (true) {
                    val read = input.read(buffer)
                    if (read == -1) break
                    total += read
                    if (total > MAX_BACKUP_BYTES) {
                        callback?.error(
                            "FILE_TOO_LARGE",
                            "Selected file is too large for an ojTracker backup.",
                            null,
                        )
                        return
                    }
                    out.write(buffer, 0, read)
                }
                out.toByteArray()
            }
            callback?.success(String(bytes, StandardCharsets.UTF_8))
        } catch (e: Exception) {
            callback?.error("READ_FAILED", e.message, null)
        }
    }
}
