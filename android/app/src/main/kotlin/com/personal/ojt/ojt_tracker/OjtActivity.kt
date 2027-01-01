package com.personal.ojt.ojt_tracker

import android.app.Activity
import android.app.ActivityManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.charset.StandardCharsets

class OjtActivity : FlutterActivity() {
    companion object {
        private const val BACKUP_CHANNEL = "com.personal.ojt.ojt_tracker/backup"
        private const val PLATFORM_CHANNEL = "com.personal.ojt.ojt_tracker/platform"
        private const val REQUEST_PICK_BACKUP = 4107
        private const val MAX_BACKUP_BYTES = 5 * 1024 * 1024
        private const val DEFAULT_ICON = "MainActivity"

        /** Theme name sent by the app -> launcher entry in AndroidManifest.xml. */
        private val THEME_ICONS = mapOf(
            "lilyPond" to "ThemeLilyPond",
            "inkLemon" to "ThemeInkLemon",
            "plumMoon" to "ThemePlumMoon",
            "sakura" to "ThemeSakura",
            "softCloud" to "ThemeSoftCloud",
            "honey" to "ThemeHoney",
            "cherry" to "ThemeCherry",
            "starlight" to "ThemeStarlight",
        )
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
                    "applyAppIcon" -> {
                        val theme = call.argument<String>("theme")
                        result.success(applyAppIcon(THEME_ICONS[theme] ?: DEFAULT_ICON))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Makes [icon] the only enabled launcher entry. Returns whether it changed.
     *
     * Android may close this task when its launcher entry is switched off, so
     * nothing is done while a share sheet or file picker is open on top.
     */
    private fun applyAppIcon(icon: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val outdated = (THEME_ICONS.values + DEFAULT_ICON)
            .filter { it != icon && isIconEnabled(it) }
        if (outdated.isEmpty() && isIconEnabled(icon)) return false
        if (!isOnlyActivityInTask()) return false
        // Enable first, so the app is never without a launcher entry.
        setIconEnabled(icon, true)
        outdated.forEach { setIconEnabled(it, false) }
        return true
    }

    private fun iconComponent(icon: String) =
        ComponentName(packageName, "${OjtActivity::class.java.`package`!!.name}.$icon")

    private fun isIconEnabled(icon: String): Boolean =
        when (packageManager.getComponentEnabledSetting(iconComponent(icon))) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> icon == DEFAULT_ICON
            else -> false
        }

    private fun setIconEnabled(icon: String, enabled: Boolean) {
        packageManager.setComponentEnabledSetting(
            iconComponent(icon),
            if (enabled) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            } else {
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            },
            PackageManager.DONT_KILL_APP,
        )
    }

    @Suppress("DEPRECATION")
    private fun isOnlyActivityInTask(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        val manager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        return manager.appTasks.any {
            it.taskInfo.id == taskId && it.taskInfo.numActivities == 1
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
            info.versionName ?: "1.6.0"
        } catch (_: Exception) {
            "1.6.0"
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
